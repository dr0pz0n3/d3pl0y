#!/bin/bash
# certs.sh
# Created on: Mon 14 Dec 2026 07:44:13 PM CET
#
#  ____   __  ____  __
# (  _ \ /. |(  _ \/  )
#  )___/(_  _))___/ )(
# (__)    (_)(__)  (__)
#
# Description:
#  Certificate renewal script

set -euo pipefail
export PATH=/usr/local/bin:/usr/bin:/bin

DST=/root/d3pl0y/conf/certs/
install  -m 600 "$RENEWED_LINEAGE/privkey.pem"   "$DST/b0mb.key"
install  -m 644 "$RENEWED_LINEAGE/fullchain.pem" "$DST/b0mb.crt"
cd /root/d3pl0y/ && docker-compose restart
