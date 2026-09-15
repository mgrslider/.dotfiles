#!/bin/bash
# Polybar memory module z przełączaniem trybu przez kliknięcie
FLAG="/tmp/polybar_mem_mode"

# domyślny tryb: 0 = used (klasyczny), 1 = used+cache (realny)
if [ ! -f "$FLAG" ]; then
    echo 0 > "$FLAG"
fi

MODE=$(cat "$FLAG")

if [ "$1" == "toggle" ]; then
    if [ "$MODE" == "0" ]; then
        echo 1 > "$FLAG"
    else
        echo 0 > "$FLAG"
    fi
    exit 0
fi

read -r total used free shared cache avail < <(free -m | awk '/^Mem:/ {print $2, $3, $4, $5, $6, $7}')

to_gb() {
    awk -v v="$1" 'BEGIN{printf "%.1f Gb", v/1024}'
}

if [ "$MODE" == "0" ]; then
    echo "$(to_gb $used) / $(to_gb $total)"
else
    real_used=$((used + cache))
    echo "$(to_gb $real_used) / $(to_gb $avail) (cached/available)"
fi
