obj-m += hi556.o

ifeq ($(KERNELRELEASE),)
KERNEL_VERSION ?= $(shell uname -r)
KERNEL_DIR ?= /lib/modules/$(KERNEL_VERSION)/build
MODULE_DIR := $(CURDIR)

.PHONY: all clean
all:
	$(MAKE) -C $(KERNEL_DIR) M=$(MODULE_DIR) CC=x86_64-linux-gnu-gcc-14 modules

clean:
	$(MAKE) -C $(KERNEL_DIR) M=$(MODULE_DIR) clean
endif
