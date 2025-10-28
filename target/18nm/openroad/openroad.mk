# Copyright 2024 TheMapleseed Inc. All rights reserved.
# SPDX-License-Identifier: Proprietary

# ICEDRAGON 18nm OpenROAD Place & Route Configuration

IG_ROOT ?= $(shell $(BENDER) path iguana)
IG_OPENROAD_DIR := $(IG_ROOT)/target/18nm/openroad
IG_OPENROAD_OUT := $(IG_OPENROAD_DIR)/out
IG_OPENROAD_SCRIPTS := $(IG_OPENROAD_DIR)/scripts

# OpenROAD P&R targets
.PHONY: ig-openroad-pnr ig-openroad-clean

# Create output directory
$(IG_OPENROAD_OUT):
	mkdir -p $@

# OpenROAD place & route
$(IG_OPENROAD_OUT)/icedragon.v: $(IG_OPENROAD_SCRIPTS)/chip_18nm.tcl | $(IG_OPENROAD_OUT)
	cd $(IG_OPENROAD_DIR) && openroad -no_init scripts/chip_18nm.tcl

ig-openroad-pnr: $(IG_OPENROAD_OUT)/icedragon.v

ig-openroad-clean:
	rm -rf $(IG_OPENROAD_OUT)

# Include in main build
IG_ALL += $(IG_OPENROAD_OUT)/icedragon.v
