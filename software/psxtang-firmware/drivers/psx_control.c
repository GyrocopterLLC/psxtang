#include "psx_control.h"
#include "psx_intf.h"
#include "delay_util.h"

uint32_t psx_control_get(void)
{
    return PSX_CONTROL->CTRL;
}

void psx_control_set_bits(uint32_t bits)
{
    PSX_CONTROL->CTRL = PSX_CONTROL->CTRL | bits;
}

void psx_control_clear_bits(uint32_t bits)
{
    PSX_CONTROL->CTRL = PSX_CONTROL->CTRL & ~bits;
}

void psx_hold(void)
{
    psx_control_set_bits(PSX_CONTROL_CTRL_RESET | PSX_CONTROL_CTRL_PAUSE);
}

void psx_run(void)
{
    psx_control_clear_bits(PSX_CONTROL_CTRL_RESET | PSX_CONTROL_CTRL_PAUSE);
}

void psx_pause(bool pause)
{
    if (pause)
        psx_control_set_bits(PSX_CONTROL_CTRL_PAUSE);
    else
        psx_control_clear_bits(PSX_CONTROL_CTRL_PAUSE);
}

void psx_set_fastboot(bool enable)
{
    if (enable)
        psx_control_set_bits(PSX_CONTROL_CTRL_FASTBOOT);
    else
        psx_control_clear_bits(PSX_CONTROL_CTRL_FASTBOOT);
}

void psx_set_ram8mb(bool enable)
{
    if (enable)
        psx_control_set_bits(PSX_CONTROL_CTRL_RAM8MB);
    else
        psx_control_clear_bits(PSX_CONTROL_CTRL_RAM8MB);
}

void psx_pad_set(unsigned port, uint32_t state)
{
    if (port == 1)
        PSX_CONTROL->PAD1_STATE = state;
    else if (port == 2)
        PSX_CONTROL->PAD2_STATE = state;
}

void psx_pad_set_analog(unsigned port, int8_t lx, int8_t ly, int8_t rx, int8_t ry)
{
    if (port == 1)
        PSX_CONTROL->PAD1_ANALOG = PSX_PAD_ANALOG(lx, ly, rx, ry);
    else if (port == 2)
        PSX_CONTROL->PAD2_ANALOG = PSX_PAD_ANALOG(lx, ly, rx, ry);
}

void psx_memcard_insert(unsigned card, bool inserted)
{
    if (card < 1 || card > 2)
        return;
    // keep the other card's bit; never write 1 to the written flags here
    uint32_t v = PSX_CONTROL->MEMCARD & (PSX_MEMCARD_INSERTED(1) | PSX_MEMCARD_INSERTED(2));
    if (inserted)
        v |= PSX_MEMCARD_INSERTED(card);
    else
        v &= ~PSX_MEMCARD_INSERTED(card);
    PSX_CONTROL->MEMCARD = v;
}

bool psx_memcard_written(unsigned card)
{
    if (card < 1 || card > 2)
        return false;
    return (PSX_CONTROL->MEMCARD & PSX_MEMCARD_WRITTEN(card)) != 0;
}

void psx_memcard_clear_written(unsigned card)
{
    if (card < 1 || card > 2)
        return;
    uint32_t v = PSX_CONTROL->MEMCARD & (PSX_MEMCARD_INSERTED(1) | PSX_MEMCARD_INSERTED(2));
    PSX_CONTROL->MEMCARD = v | PSX_MEMCARD_WRITTEN(card);
}

static uint32_t get_le32(const uint8_t *p)
{
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

bool psx_exe_parse(const uint8_t *header, size_t len, psx_exe_info_t *info)
{
    static const char magic[8] = { 'P', 'S', '-', 'X', ' ', 'E', 'X', 'E' };

    if (len < 0x38u)
        return false;
    for (unsigned i = 0; i < sizeof(magic); i++) {
        if (header[i] != (uint8_t)magic[i])
            return false;
    }

    info->pc        = get_le32(header + 0x10);
    info->gp        = get_le32(header + 0x14);
    info->load_addr = get_le32(header + 0x18);
    info->size      = get_le32(header + 0x1C);

    // the stack is given as a base and a size; most EXEs leave both 0 and set SP themselves
    uint32_t sp_base = get_le32(header + 0x30);
    uint32_t sp_size = get_le32(header + 0x34);
    info->sp = (sp_base != 0) ? (sp_base + sp_size) : 0;
    return true;
}

void psx_exe_start(const psx_exe_info_t *info)
{
    PSX_CONTROL->INITIAL_PC = info->pc;
    PSX_CONTROL->INITIAL_GP = info->gp;
    PSX_CONTROL->LOAD_ADDR  = info->load_addr;
    PSX_CONTROL->FILE_SIZE  = info->size;
    PSX_CONTROL->STACK_PTR  = info->sp;

    // memorymux latches LOADEXE on the PSX clock without a synchronizer, so hold it for many
    // PSX cycles. It must not stay set: while it is high the load is latched again after the
    // copy finishes, and the EXE would be copied and restarted over and over.
    psx_control_set_bits(PSX_CONTROL_CTRL_LOADEXE);
    usec_delay(10);
    psx_control_clear_bits(PSX_CONTROL_CTRL_LOADEXE);
}
