# Thanks to Job Vranish (https://spin.atomicobject.com/2016/08/26/makefile-c-projects/)
TARGET_EXEC := psxtang-firmware
LINKER_OUTPUT := $(TARGET_EXEC).adx

ifndef ANDESIGHT_ROOT
ANDESIGHT_ROOT=/cygdrive/D/Andestech/AndeSight_RDS_v511
endif

ifndef CROSS_COMPILE
CROSS_COMPILE=riscv32-elf-
endif

-include ../makefile.init

BSP_DIR := ../bsp
BUILD_DIR := ./build
SRC_DIRS := \
./				    \
./config 			\
./fatfs				\
./sd				\
./drivers			\
./usb				\
./cd				\
./freertos			\

BSP_DIRS := \
$(BSP_DIR)/ae350 	\
$(BSP_DIR)/driver/ae350 \
$(BSP_DIR)/driver/include \
$(BSP_DIR)/lib 		\

SAG_SRCS := $(BSP_DIR)/sag/ae350-ddr-smallstack.sag
SAG_FILE := $(BSP_DIR)/sag/ae350-ddr-smallstack.sag

# Find all the C and C++ files we want to compile
# Note the single quotes around the * expressions. The shell will incorrectly expand these otherwise, but we want to send the * directly to the find command.
SRCS := $(sort $(shell find $(SRC_DIRS) -name '*.cpp' -or -name '*.c' -or -name '*.S'))
BSP_ASM_SRCS := $(shell find $(BSP_DIRS) -name '*.S')
BSP_C_SRCS := $(shell find $(BSP_DIRS) -name '*.c')
BSP_CC_SRCS := $(shell find $(BSP_DIRS) -name '*.cpp' -or -name '*.cc')

# Prepends BUILD_DIR and appends .o to every src file
# As an example, ./your_dir/hello.cpp turns into ./build/./your_dir/hello.cpp.o
OBJS := $(SRCS:%=$(BUILD_DIR)/%.o)
BSP_ASM_OBJS := $(BSP_ASM_SRCS:$(BSP_DIR)/%=$(BUILD_DIR)/bsp/%.o)
BSP_C_OBJS := $(BSP_C_SRCS:$(BSP_DIR)/%=$(BUILD_DIR)/bsp/%.o)
BSP_CC_OBJS := $(BSP_CC_SRCS:$(BSP_DIR)/%=$(BUILD_DIR)/bsp/%.o)
BSP_OBJS := $(BSP_ASM_OBJS) $(BSP_C_OBJS) $(BSP_CC_OBJS)

# TinyUSB host stack, from the submodule (configured by usb/tusb_config.h)
TUSB_DIR := ../tinyusb/src
TUSB_SRCS := \
$(TUSB_DIR)/tusb.c \
$(TUSB_DIR)/common/tusb_fifo.c \
$(TUSB_DIR)/host/usbh.c \
$(TUSB_DIR)/host/hub.c \
$(TUSB_DIR)/class/hid/hid_host.c \

TUSB_OBJS := $(TUSB_SRCS:$(TUSB_DIR)/%=$(BUILD_DIR)/tinyusb/%.o)


# String substitution (suffix version without %).
# As an example, ./build/hello.cpp.o turns into ./build/hello.cpp.d
DEPS := $(OBJS:.o=.d)
BSP_DEPS := $(BSP_ASM_OBJS:.o=.d)
BSP_DEPS += $(BSP_C_OBJS:.o=.d)
BSP_DEPS += $(BSP_CC_OBJS:.o=.d)
TUSB_DEPS := $(TUSB_OBJS:.o=.d)


# Every folder in ./src will need to be passed to GCC so that it can find header files
INC_DIRS := $(shell find $(SRC_DIRS) -type d)
INC_DIRS += $(shell find $(BSP_DIRS) -type d)
# Add a prefix to INC_DIRS. So moduleA would become -ImoduleA. GCC understands this -I flag
INC_DIRS += $(TUSB_DIR)
INC_FLAGS := $(addprefix -I,$(INC_DIRS))

# INC_FLAGS += -Ifreertos/portable/GCC/RISC-V/chip_specific_extensions/Andes_V5_RV32RV64
FLAGS ?= -Og -mcmodel=medium -g3 -Wall -mcpu=a25 -ffunction-sections -fdata-sections -c -fmessage-length=0 -fno-builtin -fomit-frame-pointer -fno-strict-aliasing -MMD -MP
# FLAGS ?= -Os -mcmodel=medium -Wall -mcpu=a25 -ffunction-sections -fdata-sections -c -fmessage-length=0 -fno-builtin -fomit-frame-pointer -fno-strict-aliasing -MMD -MP
# FreeRTOS: its trap handler calls portasmHANDLE_INTERRUPT for external interrupts (bsp interrupt.c)
FLAGS += -DDATA_RESTORE_ADDR=0x03F00000 -DUSE_FREERTOS -DportasmHANDLE_INTERRUPT=freertos_ext_interrupt -DREF_TEST_CLK -DCPUFREQ=200000000

CFLAGS = $(FLAGS) $(INC_FLAGS)
ASFLAGS = $(FLAGS) $(INC_FLAGS)
AS = $(CROSS_COMPILE)gcc
CC = $(CROSS_COMPILE)gcc

USER_OBJS :=
# thread-safe malloc under FreeRTOS: the allocator entry points go through rtos_glue.c
LIBS := -Wl,--wrap=malloc,--wrap=free,--wrap=calloc,--wrap=realloc

SYMBOL_OUTPUTS += \
$(BUILD_DIR)/$(TARGET_EXEC)_symbol.txt \

READELF_OUTPUTS += \
$(BUILD_DIR)/$(TARGET_EXEC)_readelf.txt \

OBJDUMP_OUTPUTS += \
$(BUILD_DIR)/$(TARGET_EXEC)_dump.txt \

MAPFILE_OUTPUTS += \
$(BUILD_DIR)/$(TARGET_EXEC).map \

OBJCOPY_OUTPUTS += \
$(BUILD_DIR)/$(TARGET_EXEC).bin \

SIZE_OUTPUTS += \
$(BUILD_DIR)/.PHONY.size \

LDSAG_OUT = $(BUILD_DIR)/$(notdir $(SAG_FILE:.sag=.ld))

# All Target
all: $(TARGET_EXEC).adx secondary-outputs

# Tool invocations
$(TARGET_EXEC).adx: $(OBJS) $(BSP_OBJS) $(TUSB_OBJS) $(USER_OBJS) $(LDSAG_OUT)
	@echo 'Building target: $@'
	@echo 'Invoking: Andes C Linker'
	$(CROSS_COMPILE)gcc -Og -nostartfiles -static -T"$(LDSAG_OUT)" -Wl,--gc-sections -Wl,-Map,$(MAPFILE_OUTPUTS) -o "$(TARGET_EXEC).adx" $(OBJS) $(BSP_OBJS) $(TUSB_OBJS) $(USER_OBJS) $(LIBS)
	@echo 'Finished building target: $@'
	@echo ' '

$(SYMBOL_OUTPUTS): $(LINKER_OUTPUT)
	@echo 'Invoking: NM (symbol listing)'
	$(CROSS_COMPILE)nm -n -l -C "$(TARGET_EXEC).adx" > $(SYMBOL_OUTPUTS)
	@echo 'Finished building: $@'
	@echo ' '

$(READELF_OUTPUTS): $(LINKER_OUTPUT)
	@echo 'Invoking: Readelf (ELF info listing)'
	$(CROSS_COMPILE)readelf -a "$(TARGET_EXEC).adx" > $(READELF_OUTPUTS)
	@echo 'Finished building: $@'
	@echo ' '

$(OBJDUMP_OUTPUTS): $(LINKER_OUTPUT)
	@echo 'Invoking: Objdump (disassembly)'
	$(CROSS_COMPILE)objdump -x -S -C "$(TARGET_EXEC).adx" > $(OBJDUMP_OUTPUTS)
	@echo 'Finished building: $@'
	@echo ' '

$(OBJCOPY_OUTPUTS): $(LINKER_OUTPUT)
	@echo 'Invoking: Objcopy (object content copy)'
	$(CROSS_COMPILE)objcopy -S -O binary "$(TARGET_EXEC).adx" $(OBJCOPY_OUTPUTS)
	@echo 'Finished building: $@'
	@echo ' '

$(BUILD_DIR)/.PHONY.size: $(LINKER_OUTPUT)
	@echo 'Invoking: Size (section size listing)'
	$(CROSS_COMPILE)size  "$(TARGET_EXEC).adx" | tee $(BUILD_DIR)/.PHONY.size
	@echo 'Finished building: $@'
	@echo ' '

$(LDSAG_OUT): $(SAG_SRCS)
	@echo 'Invoking: LdSaG Tool'
	nds_ldsag --version=v5 -t "$(ANDESIGHT_ROOT)/utils/nds32_template_v5.txt" "$(SAG_FILE)" -o $(LDSAG_OUT)
	@echo 'Finished building: $@'
	@echo ' '

# bsp assembly
$(BSP_ASM_OBJS) : $(BUILD_DIR)/bsp/%.o : $(BSP_DIR)/%
	@echo "Building assembly file: $<"
	$(shell mkdir -p $(dir $@))
#	#$(info ASFLAGS is $(ASFLAGS))
	$(AS) $(ASFLAGS) -MF"$(@:%.o=%.d)" -MT"$(@:%.o=%.d) $(@:%.o=%.o)" -o "$@" "$<"

# bsp c source
$(BSP_C_OBJS) : $(BUILD_DIR)/bsp/%.o : $(BSP_DIR)/%
	@echo "Building C file: $<"
#	#$(info FLAGS is $(FLAGS))#
#	#$(info INC_FLAGS is $(INC_FLAGS))
#	#$(info CFLAGS is $(CFLAGS))
	$(shell mkdir -p $(dir $@))
	$(CC) $(CFLAGS) -MF"$(@:%.o=%.d)" -MT"$(@:%.o=%.d) $(@:%.o=%.o)" -o "$@" "$<"

# tinyusb c source
$(TUSB_OBJS) : $(BUILD_DIR)/tinyusb/%.o : $(TUSB_DIR)/%
	@echo "Building C file: $<"
	$(shell mkdir -p $(dir $@))
	$(CC) $(CFLAGS) -MF"$(@:%.o=%.d)" -MT"$(@:%.o=%.d) $(@:%.o=%.o)" -o "$@" "$<"

# bsp c++ source
# $(BSP_CC_OBJS) : $(BUILD_DIR)/bsp/%.o : $(BSP_DIR)/%
# 	@echo "CXX $<"
# 	@$(MKDIR_P) $(dir $@)
# 	$(CXX) $(CXXFLAGS) -c $< -o $@

# assembly
$(BUILD_DIR)/%.S.o: %.S
	@echo "Building assembly file: $<"
	$(shell mkdir -p $(dir $@))
#	#$(info ASFLAGS is $(ASFLAGS))
	$(AS) $(ASFLAGS) -MF"$(@:%.o=%.d)" -MT"$(@:%.o=%.d) $(@:%.o=%.o)" -o "$@" "$<"

# c source
$(BUILD_DIR)/%.c.o: %.c
	@echo "Building C file: $<"
#	#$(info FLAGS is $(FLAGS))#
#	#$(info INC_FLAGS is $(INC_FLAGS))
#	#$(info CFLAGS is $(CFLAGS))
	$(shell mkdir -p $(dir $@))
	$(CC) $(CFLAGS) -MF"$(@:%.o=%.d)" -MT"$(@:%.o=%.d) $(@:%.o=%.o)" -o "$@" "$<"

# c++ source
# $(BUILD_DIR)/%.cpp.o: %.cpp
# 	@echo "CXX $<"
# 	@$(MKDIR_P) $(dir $@)
# 	$(CXX) $(CXXFLAGS) -c $< -o $@


.PHONY: all clean
clean:
	rm -r $(BUILD_DIR)

secondary-outputs: $(SYMBOL_OUTPUTS) $(READELF_OUTPUTS) $(OBJDUMP_OUTPUTS) $(OBJCOPY_OUTPUTS) $(SIZE_OUTPUTS)

-include $(DEPS) $(BSP_DEPS) $(TUSB_DEPS)

