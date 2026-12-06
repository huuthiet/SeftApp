"""Usage: python tool/flicker_audit.py build/audit  (after AUDIT=1 flutter test test/flicker_audit_test.dart)

Flags frames that look like a flicker in build/audit/<scenario>/.
- flash: frame i differs from both neighbours while the neighbours are close
  (something appears for a frame or two and disappears)
- blank: a frame much emptier than both the before and the final frame
- bright: a sudden brightness spike (white flash on a dark theme)"""
import sys, glob, os, json
import numpy as np
from PIL import Image
root = sys.argv[1]
def load(p): return np.asarray(Image.open(p).convert('L'), dtype=np.float32)
report = []
for d in sorted(glob.glob(root + '/*/')):
    name = os.path.basename(os.path.normpath(d))
    fs = [d + 'b.png'] + sorted(f for f in glob.glob(d + '[0-9]*.png'))
    ims = [load(f) for f in fs]
    n = len(ims)
    diff = lambda a, b: float(np.mean(np.abs(ims[a] - ims[b])))
    issues = []
    # transient flash over 1 or 2 frames
    for w in (1, 2):
        for i in range(1, n - w):
            a, b = i - 1, i + w
            out = min(diff(a, i), diff(i + w - 1, b))
            back = diff(a, b)
            if out > 4 and back < 0.35 * out:
                issues.append(f'flash@{i}(w{w}) out={out:.1f} back={back:.1f}')
    # blank / bright frames
    std = [float(im.std()) for im in ims]
    mean = [float(im.mean()) for im in ims]
    ref_std = min(std[0], std[-1])
    for i in range(1, n - 1):
        if std[i] < 0.6 * ref_std and ref_std > 10:
            issues.append(f'blank@{i} std={std[i]:.1f} ref={ref_std:.1f}')
        if mean[i] > max(mean[0], mean[-1]) + 12:
            issues.append(f'bright@{i} mean={mean[i]:.1f} ends={mean[0]:.1f}/{mean[-1]:.1f}')
    # motion profile: count frames with change, biggest single jump
    steps = [diff(i - 1, i) for i in range(1, n)]
    total = diff(0, n - 1)
    big = max(steps) if steps else 0
    moving = sum(1 for s in steps if s > 0.3)
    report.append((name, issues, round(big, 1), round(total, 1), moving))
for name, issues, big, total, moving in report:
    flag = '!!' if issues else '  '
    print(f'{flag} {name:45s} jump={big:5.1f} total={total:5.1f} moving={moving:2d} {"; ".join(issues[:3])}')
