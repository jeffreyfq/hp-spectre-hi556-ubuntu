#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
(( EUID == 0 )) || { echo "Run with sudo bash $0"; exit 1; }
systemctl stop v4l2-relayd
modprobe -r intel_ipu6_isys
modprobe -r hi556
modprobe hi556
modprobe intel_ipu6_isys
echo 'Restored Ubuntu camera modules. Relay is stopped.'
