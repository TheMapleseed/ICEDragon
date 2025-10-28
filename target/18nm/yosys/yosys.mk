# Copyright 2024 TheMapleseed Inc. All rights reserved.
# SPDX-License-Identifier: Proprietary

# ICEDRAGON 18nm Yosys Synthesis Configuration

IG_ROOT ?= $(shell $(BENDER) path iguana)
IG_YOSYS_DIR := $(IG_ROOT)/target/18nm/yosys
IG_YOSYS_OUT := $(IG_YOSYS_DIR)/out
IG_YOSYS_SCRIPTS := $(IG_YOSYS_DIR)/scripts

# Yosys synthesis targets
.PHONY: ig-yosys-synth ig-yosys-clean

# Create output directory
$(IG_YOSYS_OUT):
	mkdir -p $@

# Yosys synthesis
$(IG_YOSYS_OUT)/icedragon.yosys.v: $(IG_YOSYS_SCRIPTS)/yosys_synthesis_18nm.tcl | $(IG_YOSYS_OUT)
	cd $(IG_YOSYS_DIR) && yosys -s scripts/yosys_synthesis_18nm.tcl

ig-yosys-synth: $(IG_YOSYS_OUT)/icedragon.yosys.v

ig-yosys-clean:
	rm -rf $(IG_YOSYS_OUT)

# Include in main build
IG_ALL += $(IG_YOSYS_OUT)/icedragon.yosys.v
