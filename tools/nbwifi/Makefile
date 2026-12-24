# SPDX-License-Identifier: GPL-2.0-or-later
# The program for the MiSTer: static, for its Cortex-A9
CC = arm-linux-gnueabihf-gcc
nbwifi: nbwifi.c
	$(CC) -O2 -Wall -Wextra -static -s -mcpu=cortex-a9 -o $@ $<
clean:
	rm -f nbwifi
.PHONY: clean
