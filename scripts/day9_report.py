#!/usr/bin/env python3
"""Summarize Day9 test logs. Does not assert uncovered functionality."""
from pathlib import Path
import re, sys
base=Path('build')
logs=sorted(base.glob('day9_d*_s*.log'))
if not logs:
    print('No Day9 test logs yet. Run: make -f day9.mk day9-matrix')
    raise SystemExit(1)
rows=[]
for path in logs:
    text=path.read_text(errors='replace')
    marker=re.search(r'\[PASS\] DAY9 depth=(\d+) seed=(\d+) completed_frames=(\d+) accepted_writes=(\d+)',text)
    m=re.search(r'day9_d(\d+)_s(\d+)\.log',path.name)
    if not m: continue
    depth,seed=m.groups()
    ok=bool(marker) and ('FATAL:' not in text) and ('ERROR:' not in text)
    rows.append((depth,seed,'PASS' if ok else 'FAIL',marker.group(3) if marker else '—',path.as_posix()))
text='\n'.join([
    '# Day 9 系统验证报告（自动生成）',
    '',
    '注意：仅汇总当前已有日志；PASS 表示该测试脚本中的检查通过，并不等于覆盖率 100%。',
    '',
    '| FIFO 深度 | 种子 | 状态 | 完成帧数 | 运行日志 |',
    '|---:|---:|---|---:|---|',
    *[f'| {d} | {s} | {st} | {cnt} | `{path}` |' for d,s,st,cnt,path in rows],
    '',
    '## 建议补充（手动）',
    '- RTL Git commit：',
    '- 工具及版本：',
    '- 失败用例与最小复现步骤：',
    '- 修复前后波形：',
    '- 未覆盖的功能和已知限制：',
])+'\n'
p=Path('build/day9_verification_report.md');p.write_text(text,encoding='utf-8')
print('\n'+text)
print('Written:',p)
if any(r[2]!='PASS' for r in rows): sys.exit(1)
