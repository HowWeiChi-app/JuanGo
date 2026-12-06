#!/bin/sh
# Python 與 Swift 引擎的共用案例
set -e
cd "$(dirname "$0")"
python3 cases.py
out="${TMPDIR:-/tmp}/wordwar_check"
xcrun swiftc -O -parse-as-library ../../ios/JuanGo/WordWarEngine.swift ../../ios/JuanGo/WordWarStages.swift ../../ios/JuanGo/WordWarItems.swift ../../ios/JuanGo/WordWarBalance.swift ../../ios/JuanGo/WordWarTactics.swift check.swift -o "$out"
"$out"
rm -rf __pycache__
