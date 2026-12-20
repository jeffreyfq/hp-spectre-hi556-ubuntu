# SPDX-License-Identifier: GPL-2.0-only
obj-m := hi556.o
ifeq ($(KERNELRELEASE),)
KERNEL_DIR ?= /lib/modules/$(shell uname -r)/build
.PHONY: all clean
all:
	$(MAKE) -C "$(KERNEL_DIR)" M="$(CURDIR)" modules
clean:
	$(MAKE) -C "$(KERNEL_DIR)" M="$(CURDIR)" clean
endif
