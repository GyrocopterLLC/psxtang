// TinyUSB host controller driver (HCD) for the two usb_host_wb ports.
//
// TinyUSB's host stack drives a single controller, so both physical ports are presented to it
// as a two port hub on root port 0. The hub is emulated here: requests to it are answered in
// software, its ports map to the physical controllers, and devices on them are reached directly
// (no split / PRE packets, so low speed devices work as if attached to a root port).
//
// Each controller runs single transactions; this file splits transfers into packets, keeps the
// data toggles, retries NAKed and failed packets, and paces interrupt endpoints by bInterval.
//
// Interrupts: a controller's DONE interrupt (IRQ_USB1_SOURCE / IRQ_USB2_SOURCE) finishes the
// transaction on the bus and starts the next one. Attach / detach debouncing and hub port reset
// timing have no interrupt, so the application must still call tuh_int_handler(0, false) from
// its main loop (usb_app_task() does); that call also completes transactions when interrupts
// are off.

#include "tusb_option.h"

#if CFG_TUH_ENABLED && (CFG_TUSB_MCU == OPT_MCU_NONE)

#include <stdio.h>
#include <string.h>
#include "host/hcd.h"
#include "host/usbh.h"
#include "host/hub.h"
#include "platform.h"
#include "usb_host.h"
#include "delay_util.h"

#define HCD_NPORTS              2
#define HCD_EP_MAX              24
#define HCD_IRQ_PRIORITY        1
#define HCD_ERROR_RETRIES       3       // timeouts / CRC errors in a row before a transfer fails
#define ATTACH_DEBOUNCE_MS      5       // usbh debounces again after the hub reports the change
#define DETACH_DEBOUNCE_MS      3       // SE0 this long (not an EOP or keep-alive) is a detach
#define DETACH_MIN_SAMPLES      4
#define PORT_RESET_MS           12      // usbh checks for the end of a hub port reset after 20 ms
#define FRAME_MASK              0x7FFu
#define VHUB                    0xFFu   // hcd_ep_t.port of endpoints of the emulated hub

// hub port status (wPortStatus) and change (wPortChange) bits
#define PORT_STAT_CONNECTION    0x0001u
#define PORT_STAT_ENABLE        0x0002u
#define PORT_STAT_RESET         0x0010u
#define PORT_STAT_POWER         0x0100u
#define PORT_STAT_LOW_SPEED     0x0200u
#define PORT_CHG_CONNECTION     0x0001u
#define PORT_CHG_ENABLE         0x0002u
#define PORT_CHG_SUSPEND        0x0004u
#define PORT_CHG_OVER_CURRENT   0x0008u
#define PORT_CHG_RESET          0x0010u

typedef struct {
  bool     used;
  uint8_t  port;            // physical port, or VHUB
  uint8_t  daddr;
  uint8_t  ep_num;
  bool     dir_in;          // direction of a non control endpoint
  uint8_t  type;            // tusb_xfer_type_t
  uint16_t mps;
  uint16_t interval;        // frames between polls of an interrupt endpoint

  bool     pending;         // a transfer is queued or in progress
  bool     is_setup;
  bool     xfer_in;         // direction of the current transfer
  uint8_t  ctrl_dir;        // control: direction of the last data/status stage, 0xFF after SETUP
  uint8_t  toggle;          // DATA0 / DATA1 for the next packet
  uint8_t  errors;
  uint16_t next_frame;      // interrupt endpoints: earliest frame for the next attempt
  uint8_t *buf;
  uint16_t len;
  uint16_t done;
  uint8_t  setup[8];
} hcd_ep_t;

typedef struct {
  USB_RegDef *usb;
  uint32_t irq;

  int      cur;             // endpoint with a transaction on the bus, -1 for none
  bool     cur_discard;     // its transfer was aborted or closed: drop the result
  uint8_t  cur_len;         // bytes sent by the current SETUP / OUT transaction
  uint8_t  rr;              // round robin start for the next transaction
  uint32_t cur_start_ms;    // when the current transaction was started
  uint32_t lost;            // transactions whose start the controller dropped (see port_service)

  uint16_t status;          // as reported by the emulated hub
  uint16_t change;
  bool     resetting;
  uint32_t reset_start_ms;

  usb_host_line_t line_last;
  uint32_t line_since_ms;
  uint8_t  se0_samples;
  bool     conndet;         // the controller detects connect / disconnect itself (STATUS[31])

  // port_monitor() counts for the console (usbhost)
  uint32_t mon_busy;        // skipped: a transaction was on the bus
  uint32_t mon_unsteady;    // skipped: no line state held the majority of the reads
  uint32_t mon_unsteady_busy; // ... of those, the engine was busy on some of the reads
  uint16_t win_reads;       // STATUS reads in the last window
  uint32_t mon_samples;     // line samples taken
  uint32_t detaches;
} hcd_port_t;

static struct {
  hcd_port_t port[HCD_NPORTS];
  hcd_ep_t   ep[HCD_EP_MAX];

  bool     attached;        // the emulated hub has been reported on the root port
  bool     in_isr;
  bool     irq_ready;       // the USB sources have been enabled at the PLIC
  bool     stack_masked;    // TinyUSB's hcd_int_disable()
  uint8_t  lock_depth;      // our own nesting lock
  bool     cpu_masked;      // interrupts are masked at the CPU for one of the two above
  bool     saved_mie;       // mstatus.MIE before masking

  // emulated hub: response to the last control request, and its status change endpoint
  uint8_t  v_resp[32];
  uint8_t  v_resp_len;
  bool     v_stall;
  int      v_status_ep;     // hub interrupt endpoint with a transfer waiting, -1 for none

  uint32_t frame_hi;
  uint32_t frame_last;
} _hcd;

//--------------------------------------------------------------------+
// Emulated hub descriptors
//--------------------------------------------------------------------+

static const uint8_t vhub_desc_device[18] = {
  18, TUSB_DESC_DEVICE,
  0x10, 0x01,               // USB 1.1
  TUSB_CLASS_HUB, 0, 0,     // full speed hub
  64,                       // ep0 max packet
  0x00, 0x00,               // VID (none: the hub only exists inside this driver)
  0x00, 0x00,               // PID
  0x00, 0x01,               // bcdDevice
  0, 0, 0,                  // no strings
  1                         // one configuration
};

static const uint8_t vhub_desc_config[25] = {
  9, TUSB_DESC_CONFIGURATION, 25, 0, 1, 1, 0, 0xE0, 0,  // self powered
  9, TUSB_DESC_INTERFACE, 0, 0, 1, TUSB_CLASS_HUB, 0, 0, 0,
  7, TUSB_DESC_ENDPOINT, 0x81, TUSB_XFER_INTERRUPT, 1, 0, 12
};

static const uint8_t vhub_desc_hub[9] = {
  9, 0x29,                  // hub descriptor
  HCD_NPORTS,
  0x09, 0x00,               // per port power switching, per port over current (both no-ops)
  1,                        // power on to power good: 2 ms
  0,                        // hub controller current
  0x00,                     // all ports removable
  0xFF                      // port power control mask (USB 1.1 compatibility)
};

//--------------------------------------------------------------------+
// Locking: the DONE interrupts touch the same state as the API calls from tuh_task()
//--------------------------------------------------------------------+

// The lock masks interrupts at the CPU (mstatus.MIE), not at the PLIC. Turning a PLIC source
// off races with the CPU: if the source had already raised MEIP, the trap is still taken but
// the claim finds nothing enabled and returns 0. With MIE clear, a DONE that arrives in the
// meantime just stays pending and is taken once the lock is released.
static void irq_update(void) {
  bool const masked = _hcd.stack_masked || (_hcd.lock_depth > 0);
  if (masked && !_hcd.cpu_masked) {
    _hcd.saved_mie = (read_csr(NDS_MSTATUS) & MSTATUS_MIE) != 0;
    clear_csr(NDS_MSTATUS, MSTATUS_MIE);
    _hcd.cpu_masked = true;
  } else if (!masked && _hcd.cpu_masked) {
    _hcd.cpu_masked = false;
    if (_hcd.saved_mie) set_csr(NDS_MSTATUS, MSTATUS_MIE);
  }
}

static void hcd_lock(void) {
  if (_hcd.in_isr) return;      // the handler cannot be interrupted by another USB interrupt
  if (_hcd.lock_depth++ == 0) irq_update();
}

static void hcd_unlock(void) {
  if (_hcd.in_isr) return;
  if (--_hcd.lock_depth == 0) irq_update();
}

//--------------------------------------------------------------------+
// Helpers
//--------------------------------------------------------------------+

static uint32_t millis(void) {
  return tusb_time_millis_api();
}

static bool frame_reached(uint32_t now, uint16_t target) {
  return ((now - target) & FRAME_MASK) < (FRAME_MASK + 1u) / 2u;
}

static int ep_find(uint8_t daddr, uint8_t ep_addr) {
  uint8_t const num = tu_edpt_number(ep_addr);
  bool const in = (tu_edpt_dir(ep_addr) == TUSB_DIR_IN);
  for (int i = 0; i < HCD_EP_MAX; i++) {
    hcd_ep_t const* ep = &_hcd.ep[i];
    if (!ep->used || ep->daddr != daddr || ep->ep_num != num) continue;
    // a control endpoint takes both directions
    if (ep->type == TUSB_XFER_CONTROL || ep->dir_in == in) return i;
  }
  return -1;
}

static void ep_finish(hcd_ep_t* ep, xfer_result_t result) {
  ep->pending = false;
  ep->errors = 0;
  uint8_t const ep_addr = (uint8_t) (ep->ep_num | (ep->xfer_in ? TUSB_DIR_IN_MASK : 0));
  hcd_event_xfer_complete(ep->daddr, ep_addr, ep->done, result, _hcd.in_isr);
}

static void ep_error(hcd_ep_t* ep, uint32_t frame) {
  if (++ep->errors > HCD_ERROR_RETRIES) {
    ep_finish(ep, XFER_RESULT_FAILED);
  } else if (ep->type == TUSB_XFER_INTERRUPT) {
    ep->next_frame = (uint16_t) ((frame + 1u) & FRAME_MASK);
  }
}

// the transaction on the bus no longer belongs to a live transfer
static void cancel_current(int idx) {
  for (int p = 0; p < HCD_NPORTS; p++) {
    if (_hcd.port[p].cur >= 0 && _hcd.port[p].cur == idx) _hcd.port[p].cur_discard = true;
  }
  if (_hcd.v_status_ep == idx) _hcd.v_status_ep = -1;
}

//--------------------------------------------------------------------+
// Transactions on a physical port
//--------------------------------------------------------------------+

static void transaction_done(hcd_port_t* pt, uint32_t result) {
  hcd_ep_t* ep = &_hcd.ep[pt->cur];
  pt->cur = -1;
  if (pt->cur_discard) {
    pt->cur_discard = false;
    return;
  }

  uint32_t const frame = usb_host_frame_number(pt->usb);
  uint8_t const pid = USB_HOST_RESULT_PID(result);

  if (pid == USB_RESULT_PID_STALL) {
    ep_finish(ep, XFER_RESULT_STALLED);
    return;
  }
  if (pid == USB_RESULT_PID_NACK) {
    // not an error: the device has nothing yet (IN) or is not ready (OUT)
    ep->errors = 0;
    if (ep->type == TUSB_XFER_INTERRUPT) {
      ep->next_frame = (uint16_t) ((frame + ep->interval) & FRAME_MASK);
    }
    return;
  }

  if (!ep->xfer_in) {
    // SETUP or OUT: the device answers with a handshake
    if (pid != USB_RESULT_PID_ACK) {
      ep_error(ep, frame);
      return;
    }
    ep->errors = 0;
    ep->toggle ^= 1u;
    ep->done = (uint16_t) (ep->done + pt->cur_len);
    if (ep->is_setup) {
      ep->is_setup = false;
      ep_finish(ep, XFER_RESULT_SUCCESS);
    } else if (ep->done >= ep->len) {
      ep_finish(ep, XFER_RESULT_SUCCESS);
    }
    return;
  }

  // IN: the device answers with DATA0/1 (which the controller has already ACKed if it was good)
  if ((pid != USB_RESULT_PID_DATA0 && pid != USB_RESULT_PID_DATA1) || (result & USB_HOST_RESULT_ERRORS)) {
    ep_error(ep, frame);
    return;
  }
  ep->errors = 0;

  uint8_t const expected = ep->toggle ? USB_RESULT_PID_DATA1 : USB_RESULT_PID_DATA0;
  if (pid != expected) {
    // our ACK of the previous packet was lost and the device sent it again: drop the copy
    return;
  }
  ep->toggle ^= 1u;

  uint16_t const n = (uint16_t) USB_HOST_RESULT_LEN(result);
  uint16_t const room = (uint16_t) (ep->len - ep->done);
  if (n > room) {
    // babble: more than the transfer asked for
    ep->done = (uint16_t) (ep->done + usb_host_read_rx(pt->usb, ep->buf + ep->done, room));
    ep_finish(ep, XFER_RESULT_FAILED);
    return;
  }
  ep->done = (uint16_t) (ep->done + usb_host_read_rx(pt->usb, ep->buf + ep->done, n));

  // a short packet (including zero length) or a full buffer ends the transfer
  if (n < ep->mps || ep->done >= ep->len) {
    ep_finish(ep, XFER_RESULT_SUCCESS);
  }
}

static void transaction_start_next(uint8_t p) {
  hcd_port_t* pt = &_hcd.port[p];
  uint32_t frame = 0;
  bool frame_read = false;

  for (int k = 0; k < HCD_EP_MAX; k++) {
    int const i = (pt->rr + k) % HCD_EP_MAX;
    hcd_ep_t* ep = &_hcd.ep[i];
    if (!ep->used || !ep->pending || ep->port != p) continue;

    if (ep->type == TUSB_XFER_INTERRUPT) {
      if (!frame_read) {
        frame = usb_host_frame_number(pt->usb);
        frame_read = true;
      }
      if (!frame_reached(frame, ep->next_frame)) continue;
    }

    usb_host_token_t token;
    uint8_t len = 0;
    if (ep->is_setup) {
      token = USB_HOST_TOKEN_SETUP;
      len = 8;
    } else if (ep->xfer_in) {
      token = USB_HOST_TOKEN_IN;
    } else {
      token = USB_HOST_TOKEN_OUT;
      uint16_t const remain = (uint16_t) (ep->len - ep->done);
      len = (uint8_t) tu_min16(remain, ep->mps);
    }

    if (token != USB_HOST_TOKEN_IN) {
      uint8_t const* src = ep->is_setup ? ep->setup : (ep->buf + ep->done);
      usb_host_flush_tx(pt->usb);
      (void) usb_host_write_tx(pt->usb, src, len);
    }

    bool const data1 = !ep->is_setup && ep->toggle;
    if (!usb_host_start(pt->usb, ep->daddr, ep->ep_num, token, data1, len)) return;

    pt->cur = i;
    pt->cur_start_ms = millis();
    pt->cur_discard = false;
    pt->cur_len = len;
    pt->rr = (uint8_t) ((i + 1) % HCD_EP_MAX);
    return;
  }
}

// A transaction takes at most a frame. Longer without DONE, with the engine idle and nothing
// queued, means the controller never took the start: src/usb_host_wb.sv ignores an XFER write
// while it is sending the SOF / keep-alive, which can begin between the busy check and the write
// in usb_host_start(). Without this the port waited for that DONE forever (no reports, no
// attach / detach). The window is wider while the PSX keeps DDR3 busy (CD loading), because the
// AE350 then runs slower from DDR3.
#define XFER_LOST_MS 5

// finish the transaction on the bus if it is done, then start the next one
static void port_service(uint8_t p) {
  hcd_port_t* pt = &_hcd.port[p];
  if (pt->cur >= 0) {
    uint32_t result;
    if (usb_host_poll_done(pt->usb, &result)) {
      transaction_done(pt, result);
    } else {
      if ((millis() - pt->cur_start_ms) < XFER_LOST_MS) return;
      if (usb_host_busy(pt->usb)) return;
      // DONE is raised on the same clock edge as the engine goes idle: look once more
      if (usb_host_poll_done(pt->usb, &result)) {
        transaction_done(pt, result);
      } else {
        // the start was dropped: the endpoint is still pending, start it again
        pt->lost++;
        pt->cur = -1;
        pt->cur_discard = false;
      }
    }
  }
  if (pt->resetting || !(pt->status & PORT_STAT_ENABLE)) return;
  transaction_start_next(p);
}

uint32_t hcd_psxtang_lost_starts(uint8_t p) {
  return (p < HCD_NPORTS) ? _hcd.port[p].lost : 0;
}

static bool port_line_level(hcd_port_t* pt, usb_host_line_t* line);

// For the console: the port as the hub reports it, and the line right now (a few reads, as
// port_monitor() takes it). An empty port must read SE0; J there means the lines float.
void hcd_psxtang_port_report(uint8_t p) {
  static const char* const names[4] = { "SE0 (both low)", "D+ high", "D- high", "SE1 (both high)" };
  if (p >= HCD_NPORTS) return;
  hcd_port_t* pt = &_hcd.port[p];
  hcd_lock();
  uint16_t const status = pt->status;
  int const cur = pt->cur;
  usb_host_line_t line;
  bool const steady = (cur < 0) && port_line_level(pt, &line);
  uint32_t const raw = pt->usb->STATUS;
  uint16_t const change = pt->change;
  int const status_ep = _hcd.v_status_ep;
  uint32_t const se0_ms = millis() - pt->line_since_ms;
  uint8_t const se0_samples = pt->se0_samples;
  uint32_t const busy_n = pt->mon_busy, unsteady_n = pt->mon_unsteady, samples_n = pt->mon_samples;
  uint32_t const detaches = pt->detaches;
  uint32_t const unsteady_busy = pt->mon_unsteady_busy;
  unsigned const win_reads = pt->win_reads;
  hcd_unlock();
  printf("port %u: %s%s%s, line %s%s, engine %s, %s\n", p + 1,
         (status & PORT_STAT_CONNECTION) ? "connected" : "empty",
         (status & PORT_STAT_LOW_SPEED) ? " (low speed)" : "",
         (status & PORT_STAT_ENABLE) ? ", enabled" : "",
         names[(steady ? line : (raw & USB_STATUS_LINESTATE_MASK)) & 3u],
         steady ? "" : " (not steady)",
         (raw & USB_STATUS_BUSY) ? "busy" : "idle",
         pt->conndet ? ((raw & USB_STATUS_CONN) ? "detector: attached" : "detector: nothing attached")
                     : "no connect detector (line sampling)");
  printf("  change %04x, hub status request %s, transaction %d, line unchanged %u ms (%u samples)\n",
         change, status_ep >= 0 ? "waiting" : "not armed", cur, (unsigned) se0_ms, se0_samples);
  printf("  monitor: %u samples, %u skipped busy, %u not steady (%u with the engine busy), %u detaches, %u idle reads per sample\n",
         (unsigned) samples_n, (unsigned) busy_n, (unsigned) unsteady_n, (unsigned) unsteady_busy, (unsigned) detaches, win_reads);
}

static void port_isr(uint8_t p) {
  _hcd.in_isr = true;
  port_service(p);
  _hcd.in_isr = false;
}

// strong definitions of the BSP's weak handlers (bsp/ae350/interrupt.c)
void usb1_irq_handler(void) {
  port_isr(0);
}

void usb2_irq_handler(void) {
  port_isr(1);
}

//--------------------------------------------------------------------+
// Physical port state, reported through the emulated hub
//--------------------------------------------------------------------+

// Read the line as a level: the state on at least 3/4 of the reads taken while the engine is
// idle, over at least LINE_WINDOW_US. EOPs and low speed keep-alives are SE0 for about 1.3 us,
// and a packet toggles J/K, so neither passes for a level.
//
// Reads with the engine busy are left out: the line then shows the SOF, keep-alive or
// transaction we are sending, not the device. That matters because the poll is phase locked to
// the frame: SOF is switched on from the poll (end of a port reset), so the frame timer starts
// there, and the tick and the USB clock come from the same oscillator and drift apart only over
// seconds. Every SOF / keep-alive then falls in or next to the sample window, and its J/K could
// outvote the SE0 of an empty port (full speed unplugs were missed or took seconds).
//
// Requiring every read to agree was too strict on hardware (an empty port, held only by the 15k
// pull-downs, almost never passed). Returns false when there were too few idle reads or no
// state held the majority; that sample is not counted.
#define LINE_WINDOW_US      4
#define LINE_MAX_US         30      // a SOF or keep-alive takes a few us
#define LINE_MIN_READS      4       // idle reads needed for a sample

static bool port_line_level(hcd_port_t* pt, usb_host_line_t* line) {
  uint64_t const us = CPUFREQ / 1000000u;
  uint64_t const start = rdmcycle();
  uint16_t count[4] = { 0, 0, 0, 0 };
  uint16_t n = 0;
  bool busy = false;
  for (;;) {
    uint32_t const st = pt->usb->STATUS;
    if (st & USB_STATUS_BUSY) {
      busy = true;
    } else {
      count[st & USB_STATUS_LINESTATE_MASK]++;
      n++;
    }
    uint64_t const t = rdmcycle() - start;
    if ((t >= us * LINE_WINDOW_US && n >= LINE_MIN_READS) || t >= us * LINE_MAX_US) break;
  }
  pt->win_reads = n;
  if (n < LINE_MIN_READS) {
    pt->mon_unsteady_busy++;
    return false;
  }

  unsigned best = 0;
  for (unsigned i = 1; i < 4; i++) {
    if (count[i] > count[best]) best = i;
  }
  if ((uint32_t) count[best] * 4u < (uint32_t) n * 3u) {
    if (busy) pt->mon_unsteady_busy++;
    return false;
  }
  *line = (usb_host_line_t) best;
  return true;
}

static void port_line_track_reset(hcd_port_t* pt) {
  pt->line_last = usb_host_line_state(pt->usb);
  pt->line_since_ms = millis();
  pt->se0_samples = 0;
}

static void port_disable(hcd_port_t* pt) {
  pt->status &= (uint16_t) ~PORT_STAT_ENABLE;
  usb_host_sof_enable(pt->usb, false);
  if (pt->cur >= 0) pt->cur_discard = true;
}

static void port_attach(hcd_port_t* pt, bool ls) {
  usb_host_set_low_speed(pt->usb, ls);
  pt->status |= PORT_STAT_CONNECTION;
  if (ls) {
    pt->status |= PORT_STAT_LOW_SPEED;
  } else {
    pt->status &= (uint16_t) ~PORT_STAT_LOW_SPEED;
  }
  pt->change |= PORT_CHG_CONNECTION;
}

static void port_detach(hcd_port_t* pt) {
  port_disable(pt);
  pt->detaches++;
  pt->status &= (uint16_t) ~(PORT_STAT_CONNECTION | PORT_STAT_LOW_SPEED);
  pt->change |= PORT_CHG_CONNECTION;
}

// Controllers with the connect detector (src/usb_host_wb.sv, USB 2.0 TDDIS / TDCNN timing in
// hardware): STATUS[3] says whether a device is attached, IRQ[1] that it changed since the last
// look, which also catches an unplug and replug between two polls. Attach is still debounced
// here; a detach is taken at once.
static void port_monitor_conndet(hcd_port_t* pt, uint32_t now) {
  uint32_t const st = pt->usb->STATUS;
  bool const conn = (st & USB_STATUS_CONN) != 0;
  bool changed = false;
  if (pt->usb->IRQ & USB_IRQ_CONN) {
    pt->usb->IRQ = USB_IRQ_CONN;
    changed = true;
  }
  pt->mon_samples++;

  if (!(pt->status & PORT_STAT_CONNECTION)) {
    if (!conn || changed) {
      pt->line_since_ms = now;            // debounce the attach from here
      return;
    }
    if ((now - pt->line_since_ms) >= ATTACH_DEBOUNCE_MS) port_attach(pt, (st & USB_STATUS_CONN_LS) != 0);
    return;
  }

  if (!conn || changed) {
    port_detach(pt);
    pt->line_since_ms = now;
  }
}

static void port_monitor(uint8_t p) {
  hcd_port_t* pt = &_hcd.port[p];
  uint32_t const now = millis();

  if (pt->resetting) {
    if ((now - pt->reset_start_ms) < PORT_RESET_MS) return;
    usb_host_bus_reset(pt->usb, false);
    pt->resetting = false;
    pt->status &= (uint16_t) ~PORT_STAT_RESET;
    if (pt->status & PORT_STAT_CONNECTION) {
      usb_host_sof_enable(pt->usb, true);
      pt->status |= PORT_STAT_ENABLE;
    }
    pt->change |= PORT_CHG_RESET;
    port_line_track_reset(pt);    // our own SE0 must not count towards a detach
    return;
  }

  if (pt->conndet) {
    port_monitor_conndet(pt, now);
    return;
  }

  // the line is only meaningful between transactions
  if (pt->cur >= 0) {
    pt->mon_busy++;
    return;
  }

  usb_host_line_t line;
  if (!port_line_level(pt, &line)) {
    pt->mon_unsteady++;
    return;
  }
  pt->mon_samples++;
  if (line != pt->line_last) {
    pt->line_last = line;
    pt->line_since_ms = now;
    pt->se0_samples = 0;
  }

  if (!(pt->status & PORT_STAT_CONNECTION)) {
    bool const idle_j = (line == USB_HOST_LINE_FS || line == USB_HOST_LINE_LS);
    if (idle_j && (now - pt->line_since_ms) >= ATTACH_DEBOUNCE_MS) {
      port_attach(pt, line == USB_HOST_LINE_LS);
    }
    return;
  }

  // EOPs and low speed keep-alives are SE0 for a microsecond or two, so a detach needs SE0 on
  // every sample over a few milliseconds
  if (line == USB_HOST_LINE_SE0) {
    if (pt->se0_samples < 255) pt->se0_samples++;
    if ((now - pt->line_since_ms) >= DETACH_DEBOUNCE_MS && pt->se0_samples >= DETACH_MIN_SAMPLES) {
      port_detach(pt);
    }
  }
}

//--------------------------------------------------------------------+
// Emulated hub
//--------------------------------------------------------------------+

// complete a waiting status change transfer if a port has something to report
static void vhub_status_check(void) {
  if (_hcd.v_status_ep < 0) return;
  uint8_t bitmap = 0;
  for (int p = 0; p < HCD_NPORTS; p++) {
    if (_hcd.port[p].change) bitmap |= (uint8_t) (1u << (p + 1));
  }
  if (bitmap == 0) return;

  hcd_ep_t* ep = &_hcd.ep[_hcd.v_status_ep];
  _hcd.v_status_ep = -1;
  ep->buf[0] = bitmap;
  ep->done = 1;
  ep_finish(ep, XFER_RESULT_SUCCESS);
}

static void vhub_respond(const void* data, uint16_t len, uint16_t wlength) {
  len = tu_min16(len, wlength);
  len = tu_min16(len, sizeof(_hcd.v_resp));
  memcpy(_hcd.v_resp, data, len);
  _hcd.v_resp_len = (uint8_t) len;
}

static void vhub_port_feature(uint8_t p, uint16_t feature, bool set) {
  hcd_port_t* pt = &_hcd.port[p];
  if (set) {
    switch (feature) {
      case HUB_FEATURE_PORT_RESET:
        if (pt->status & PORT_STAT_CONNECTION) {
          if (pt->cur >= 0) pt->cur_discard = true;
          usb_host_bus_reset(pt->usb, true);     // also stops SOF
          pt->status = (uint16_t) ((pt->status | PORT_STAT_RESET) & ~PORT_STAT_ENABLE);
          pt->resetting = true;
          pt->reset_start_ms = millis();
        }
        break;
      case HUB_FEATURE_PORT_POWER:
        pt->status |= PORT_STAT_POWER;
        break;
      default:
        break;      // suspend etc.: accepted, no effect
    }
  } else {
    switch (feature) {
      case HUB_FEATURE_PORT_ENABLE:              port_disable(pt); break;
      case HUB_FEATURE_PORT_POWER:               pt->status &= (uint16_t) ~PORT_STAT_POWER; break;
      case HUB_FEATURE_PORT_CONNECTION_CHANGE:   pt->change &= (uint16_t) ~PORT_CHG_CONNECTION; break;
      case HUB_FEATURE_PORT_ENABLE_CHANGE:       pt->change &= (uint16_t) ~PORT_CHG_ENABLE; break;
      case HUB_FEATURE_PORT_SUSPEND_CHANGE:      pt->change &= (uint16_t) ~PORT_CHG_SUSPEND; break;
      case HUB_FEATURE_PORT_OVER_CURRENT_CHANGE: pt->change &= (uint16_t) ~PORT_CHG_OVER_CURRENT; break;
      case HUB_FEATURE_PORT_RESET_CHANGE:        pt->change &= (uint16_t) ~PORT_CHG_RESET; break;
      default: break;
    }
  }
}

// answer a SETUP sent to the hub; the data and status stages are completed by vhub_xfer()
static void vhub_setup(const uint8_t setup[8]) {
  tusb_control_request_t req;
  memcpy(&req, setup, sizeof(req));
  uint8_t const type = req.bmRequestType_bit.type;
  uint8_t const recipient = req.bmRequestType_bit.recipient;
  uint16_t const port = req.wIndex;
  static const uint8_t zeros[4] = { 0, 0, 0, 0 };

  _hcd.v_resp_len = 0;
  _hcd.v_stall = false;

  if (type == TUSB_REQ_TYPE_STANDARD) {
    switch (req.bRequest) {
      case TUSB_REQ_GET_DESCRIPTOR:
        switch (tu_u16_high(req.wValue)) {
          case TUSB_DESC_DEVICE:        vhub_respond(vhub_desc_device, sizeof(vhub_desc_device), req.wLength); break;
          case TUSB_DESC_CONFIGURATION: vhub_respond(vhub_desc_config, sizeof(vhub_desc_config), req.wLength); break;
          default:                      _hcd.v_stall = true; break;
        }
        break;
      case TUSB_REQ_GET_STATUS: {
        static const uint8_t self_powered[2] = { 1, 0 };
        vhub_respond(recipient == TUSB_REQ_RCPT_DEVICE ? self_powered : zeros, 2, req.wLength);
        break;
      }
      case TUSB_REQ_GET_CONFIGURATION: {
        static const uint8_t config_one = 1;
        vhub_respond(&config_one, 1, req.wLength);
        break;
      }
      case TUSB_REQ_GET_INTERFACE:
        vhub_respond(zeros, 1, req.wLength);
        break;
      case TUSB_REQ_SET_ADDRESS:            // the address only lives in TinyUSB's device table
      case TUSB_REQ_SET_CONFIGURATION:
      case TUSB_REQ_SET_INTERFACE:
      case TUSB_REQ_CLEAR_FEATURE:
      case TUSB_REQ_SET_FEATURE:
        break;
      default:
        _hcd.v_stall = true;
        break;
    }
    return;
  }

  if (type != TUSB_REQ_TYPE_CLASS) {
    _hcd.v_stall = true;
    return;
  }

  bool const port_req = (recipient == TUSB_REQ_RCPT_OTHER);
  if (port_req && (port < 1 || port > HCD_NPORTS)) {
    _hcd.v_stall = true;
    return;
  }

  switch (req.bRequest) {
    case HUB_REQUEST_GET_DESCRIPTOR:
      vhub_respond(vhub_desc_hub, sizeof(vhub_desc_hub), req.wLength);
      break;
    case HUB_REQUEST_GET_STATUS:
      if (port_req) {
        hcd_port_t const* pt = &_hcd.port[port - 1];
        uint8_t st[4] = { tu_u16_low(pt->status), tu_u16_high(pt->status),
                          tu_u16_low(pt->change), tu_u16_high(pt->change) };
        vhub_respond(st, 4, req.wLength);
      } else {
        vhub_respond(zeros, 4, req.wLength);   // hub: local power good, no over current
      }
      break;
    case HUB_REQUEST_SET_FEATURE:
    case HUB_REQUEST_CLEAR_FEATURE:
      if (port_req) vhub_port_feature((uint8_t) (port - 1), req.wValue, req.bRequest == HUB_REQUEST_SET_FEATURE);
      break;
    default:
      _hcd.v_stall = true;
      break;
  }
}

// a transfer on one of the hub's endpoints
static void vhub_xfer(int idx) {
  hcd_ep_t* ep = &_hcd.ep[idx];

  if (ep->type == TUSB_XFER_INTERRUPT) {
    // status change: held until a port has a change
    _hcd.v_status_ep = idx;
    vhub_status_check();
    return;
  }

  if (_hcd.v_stall) {
    _hcd.v_stall = false;
    ep_finish(ep, XFER_RESULT_STALLED);
    return;
  }
  if (ep->xfer_in) {
    uint16_t const n = tu_min16(ep->len, _hcd.v_resp_len);
    memcpy(ep->buf, _hcd.v_resp, n);
    ep->done = n;
  } else {
    ep->done = ep->len;     // status stage (no hub request has an OUT data stage)
  }
  ep_finish(ep, XFER_RESULT_SUCCESS);
}

//--------------------------------------------------------------------+
// Controller API
//--------------------------------------------------------------------+

bool hcd_init(uint8_t rhport, const tusb_rhport_init_t* rh_init) {
  (void) rhport;
  (void) rh_init;
  memset(&_hcd, 0, sizeof(_hcd));
  _hcd.v_status_ep = -1;

  _hcd.port[0].usb = USB1;
  _hcd.port[0].irq = IRQ_USB1_SOURCE;
  _hcd.port[1].usb = USB2;
  _hcd.port[1].irq = IRQ_USB2_SOURCE;

  for (int p = 0; p < HCD_NPORTS; p++) {
    hcd_port_t* pt = &_hcd.port[p];
    pt->cur = -1;
    pt->status = PORT_STAT_POWER;
    usb_host_init(pt->usb);
    pt->usb->CTRL |= USB_CTRL_DONE_IRQEN;
    pt->conndet = (pt->usb->STATUS & USB_STATUS_HAS_CONNDET) != 0;
    if (pt->conndet) pt->usb->IRQ = USB_IRQ_CONN;     // decide from the live state
    port_line_track_reset(pt);
  }
  return true;
}

// Polled part of the driver: call from the main loop (tuh_int_handler(0, false))
void hcd_int_handler(uint8_t rhport, bool in_isr) {
  (void) in_isr;

  hcd_lock();
  if (!_hcd.attached) {
    // the emulated hub is always plugged into the root port
    _hcd.attached = true;
    hcd_event_device_attach(rhport, false);
  }
  // Look at the line before starting anything. The other way round, an interrupt endpoint that
  // is due starts its transaction here on (nearly) every poll, and port_monitor() then always
  // found the port busy: after an unplug the pad's IN keeps being retried every frame, so the
  // detach went unnoticed until the poll drifted against the frame timing.
  for (uint8_t p = 0; p < HCD_NPORTS; p++) {
    port_monitor(p);
    port_service(p);
  }
  vhub_status_check();
  hcd_unlock();
}

// TinyUSB uses these as an on/off switch around its event queue; the first enable comes from
// tuh_rhport_init() once the controller is set up.
void hcd_int_enable(uint8_t rhport) {
  (void) rhport;
  if (!_hcd.irq_ready) {
    // the sources stay enabled at the PLIC from here on; masking is done at the CPU
    _hcd.irq_ready = true;
    for (int p = 0; p < HCD_NPORTS; p++) {
      irq_source_enable(_hcd.port[p].irq, HCD_IRQ_PRIORITY);
    }
  }
  _hcd.stack_masked = false;
  irq_update();
}

void hcd_int_disable(uint8_t rhport) {
  (void) rhport;
  _hcd.stack_masked = true;
  irq_update();
}

uint32_t hcd_frame_number(uint8_t rhport) {
  (void) rhport;
  uint32_t const f = usb_host_frame_number(_hcd.port[0].usb);
  if (f < _hcd.frame_last) _hcd.frame_hi += FRAME_MASK + 1u;
  _hcd.frame_last = f;
  return _hcd.frame_hi | f;
}

//--------------------------------------------------------------------+
// Root port API: the emulated hub sits there permanently
//--------------------------------------------------------------------+

bool hcd_port_connect_status(uint8_t rhport) {
  (void) rhport;
  return true;
}

void hcd_port_reset(uint8_t rhport) {
  (void) rhport;
}

void hcd_port_reset_end(uint8_t rhport) {
  (void) rhport;
}

tusb_speed_t hcd_port_speed_get(uint8_t rhport) {
  (void) rhport;
  return TUSB_SPEED_FULL;
}

void hcd_device_close(uint8_t rhport, uint8_t dev_addr) {
  (void) rhport;
  hcd_lock();
  for (int i = 0; i < HCD_EP_MAX; i++) {
    if (_hcd.ep[i].used && _hcd.ep[i].daddr == dev_addr) {
      cancel_current(i);
      tu_memclr(&_hcd.ep[i], sizeof(hcd_ep_t));
    }
  }
  hcd_unlock();
}

//--------------------------------------------------------------------+
// Endpoints API
//--------------------------------------------------------------------+

bool hcd_edpt_open(uint8_t rhport, uint8_t dev_addr, tusb_desc_endpoint_t const* ep_desc) {
  (void) rhport;
  uint8_t const type = ep_desc->bmAttributes.xfer;
  uint16_t const mps = tu_edpt_packet_size(ep_desc);
  TU_VERIFY(type != TUSB_XFER_ISOCHRONOUS);
  TU_VERIFY(mps <= USB_HOST_MAX_PACKET);

  // devices on the root port are the emulated hub; the rest are on its ports
  tuh_bus_info_t bus;
  tuh_bus_info_get(dev_addr, &bus);
  uint8_t port = VHUB;
  if (bus.hub_addr != 0) {
    TU_ASSERT(bus.hub_port >= 1 && bus.hub_port <= HCD_NPORTS);
    port = (uint8_t) (bus.hub_port - 1);
  }

  hcd_lock();
  int idx = ep_find(dev_addr, ep_desc->bEndpointAddress);
  if (idx < 0) {
    for (int i = 0; i < HCD_EP_MAX; i++) {
      if (!_hcd.ep[i].used) {
        idx = i;
        break;
      }
    }
  }
  if (idx < 0) {
    hcd_unlock();
    TU_ASSERT(false);
  }

  // ep0 of address 0 is opened again for every device: forget any old state
  cancel_current(idx);
  hcd_ep_t* ep = &_hcd.ep[idx];
  tu_memclr(ep, sizeof(hcd_ep_t));
  ep->used = true;
  ep->port = port;
  ep->daddr = dev_addr;
  ep->ep_num = tu_edpt_number(ep_desc->bEndpointAddress);
  ep->dir_in = (tu_edpt_dir(ep_desc->bEndpointAddress) == TUSB_DIR_IN);
  ep->type = type;
  ep->mps = mps;
  ep->interval = (type == TUSB_XFER_INTERRUPT) ? tu_max16(1, ep_desc->bInterval) : 0;
  ep->ctrl_dir = 0xFF;
  hcd_unlock();
  return true;
}

bool hcd_edpt_close(uint8_t rhport, uint8_t daddr, uint8_t ep_addr) {
  (void) rhport;
  hcd_lock();
  int const idx = ep_find(daddr, ep_addr);
  if (idx >= 0) {
    cancel_current(idx);
    tu_memclr(&_hcd.ep[idx], sizeof(hcd_ep_t));
  }
  hcd_unlock();
  return idx >= 0;
}

bool hcd_edpt_xfer(uint8_t rhport, uint8_t dev_addr, uint8_t ep_addr, uint8_t* buffer, uint16_t buflen) {
  (void) rhport;
  hcd_lock();
  int const idx = ep_find(dev_addr, ep_addr);
  if (idx < 0 || _hcd.ep[idx].pending) {
    hcd_unlock();
    return false;
  }
  hcd_ep_t* ep = &_hcd.ep[idx];

  bool const in = (tu_edpt_dir(ep_addr) == TUSB_DIR_IN);
  if (ep->type == TUSB_XFER_CONTROL) {
    // the data stage after SETUP, and the status stage after it, both start with DATA1
    if (ep->ctrl_dir != (uint8_t) in) {
      ep->toggle = 1;
      ep->ctrl_dir = (uint8_t) in;
    }
  }

  ep->xfer_in = in;
  ep->is_setup = false;
  ep->buf = buffer;
  ep->len = buflen;
  ep->done = 0;
  ep->errors = 0;
  ep->pending = true;

  if (ep->port == VHUB) {
    vhub_xfer(idx);
  } else {
    ep->next_frame = (uint16_t) usb_host_frame_number(_hcd.port[ep->port].usb);
    port_service(ep->port);     // start it now if the port is idle
  }
  hcd_unlock();
  return true;
}

bool hcd_edpt_abort_xfer(uint8_t rhport, uint8_t dev_addr, uint8_t ep_addr) {
  (void) rhport;
  hcd_lock();
  int const idx = ep_find(dev_addr, ep_addr);
  bool aborted = false;
  if (idx >= 0 && _hcd.ep[idx].pending) {
    // a transaction already on the bus finishes; its result is dropped
    cancel_current(idx);
    _hcd.ep[idx].pending = false;
    aborted = true;
  }
  hcd_unlock();
  return aborted;
}

bool hcd_setup_send(uint8_t rhport, uint8_t dev_addr, uint8_t const setup_packet[8]) {
  (void) rhport;
  hcd_lock();
  int const idx = ep_find(dev_addr, 0);
  if (idx < 0) {
    hcd_unlock();
    TU_ASSERT(false);
  }
  hcd_ep_t* ep = &_hcd.ep[idx];

  // a new SETUP replaces whatever the control endpoint was doing
  cancel_current(idx);
  memcpy(ep->setup, setup_packet, 8);
  ep->is_setup = true;
  ep->xfer_in = false;
  ep->ctrl_dir = 0xFF;
  ep->toggle = 0;
  ep->buf = ep->setup;
  ep->len = 8;
  ep->done = 0;
  ep->errors = 0;
  ep->pending = true;

  if (ep->port == VHUB) {
    vhub_setup(setup_packet);
    ep->is_setup = false;
    ep->done = 8;
    ep_finish(ep, XFER_RESULT_SUCCESS);
  } else {
    port_service(ep->port);
  }
  hcd_unlock();
  return true;
}

bool hcd_edpt_clear_stall(uint8_t rhport, uint8_t dev_addr, uint8_t ep_addr) {
  (void) rhport;
  hcd_lock();
  int const idx = ep_find(dev_addr, ep_addr);
  if (idx >= 0) _hcd.ep[idx].toggle = 0;
  hcd_unlock();
  return idx >= 0;
}

#endif
