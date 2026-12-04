#!/usr/bin/env python3
"""Generate a plum-blossom stone field with two discrete leg rows.

The route is NOT a continuous ridge. It is two independent rows of separated
stones: the left legs walk on the +y row, the right legs on the -y row. Stones
in a row are spaced ~0.40 m (close to the A1's 0.36 m fore/aft foot spacing),
radius ~0.14 m, so there is a clear gap (~0.12 m) both forwards and between the
two rows. All route stones share the same top height (0.25 m world = 0 in the
controller's odom frame), so the perceptive MPC sees a flat, discrete stepping
path. Random decoy stones fill the rest of the platform for the irregular look.

The CSV is the single source of truth: Gazebo uses it for the world, and
MapPublisher uses it for the synthetic elevation map.

Usage: python3 gen_stones_world.py
"""
import csv
import math
import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))
PLATFORM_TOP = 0.15
SEED = 7
DECOY_COUNT = 26

rng = random.Random(SEED)

# --- Two-row route -----------------------------------------------------------
# Gentle S-curve; small amplitude so a single goal still roughly follows it.
PATH_X0 = 0.78
PATH_X1 = 6.40
PATH_AMP = 0.15
PATH_WAVE = 3.6
ROW_OFFSET = 0.20       # rows at centreline +/- 0.20 m (feet are at ~+/-0.16-0.19)
SPACING = 0.40          # forward centre spacing; A1 fore/aft foot offset ~0.36
ROUTE_TOP = 0.10        # height above the 0.15 m platform -> 0.25 m top
STEP_X = 6.78           # last stones before the 0.35 m end block
STEP_R = 0.16
STEP_H = 0.15


def path_y(x):
    return PATH_AMP * math.sin(2.0 * math.pi * (x - PATH_X0) / PATH_WAVE)


# Built in lockstep so left/right stones of a pair share the same x.
left, right = [], []
x = PATH_X0
while x <= PATH_X1:
    yc = path_y(x)
    for sign, row in ((1.0, left), (-1.0, right)):
        y = yc + sign * ROW_OFFSET + rng.uniform(-0.015, 0.015)
        r = 0.14 + rng.uniform(-0.015, 0.015)
        row.append((round(x, 3), round(y, 3), round(r, 3), ROUTE_TOP))

    x += SPACING + rng.uniform(-0.02, 0.02)

# Step-up stones right before the 0.35 m end block: 0.25 -> 0.30 -> 0.35.
yc = path_y(STEP_X)
left.append((STEP_X, round(yc + ROW_OFFSET, 3), STEP_R, STEP_H))
right.append((STEP_X, round(yc - ROW_OFFSET, 3), STEP_R, STEP_H))

route = [(xx, yy, rr, hh, 'left') for (xx, yy, rr, hh) in left] + \
        [(xx, yy, rr, hh, 'right') for (xx, yy, rr, hh) in right]

# --- Decorative stones (off-route) ------------------------------------------
decoys = []
attempts = 0
while len(decoys) < DECOY_COUNT and attempts < 20000:
    attempts += 1
    x = rng.uniform(1.0, 6.55)
    y = rng.uniform(-1.55, 1.55)
    r = rng.uniform(0.10, 0.17)
    h = rng.uniform(0.06, 0.16)
    ok = True
    for (xs, ys, rs, _, _) in route:
        if math.hypot(x - xs, y - ys) < r + rs + 0.14:
            ok = False
            break
    if ok:
        for (xs, ys, rs, _) in decoys:
            if math.hypot(x - xs, y - ys) < r + rs + 0.10:
                ok = False
                break
    if ok:
        decoys.append((round(x, 3), round(y, 3), round(r, 3), round(h, 3)))

stones = list(route) + [(*s, 'decoy') for s in decoys]

with open(os.path.join(HERE, 'stones.csv'), 'w', newline='') as f:
    w = csv.writer(f)
    w.writerow(['x', 'y', 'radius', 'height'])
    for (sx, sy, sr, sh, _kind) in stones:
        w.writerow([sx, sy, sr, sh])


def box(name, size, pose, material='Gazebo/Red'):
    return f"""        <model name="{name}">
            <static>true</static>
            <pose>{pose}</pose>
            <link name="link">
                <collision name="c"><geometry><box><size>{size}</size></box></geometry></collision>
                <visual name="v"><geometry><box><size>{size}</size></box></geometry>
                    <material><script><name>{material}</name><uri>file://media/materials/scripts/gazebo.material</uri></script></material>
                </visual>
            </link>
        </model>"""


parts = []
parts.append(box('platform', '8.0 3.6 0.15', '4.0 0 0.075'))
parts.append(box('start_block', '1.2 1.6 0.25', '0.0 0 0.125'))
parts.append(box('right_block', '1.0 1.8 0.35', '7.5 0 0.175'))
for k, (x, y, r, h, kind) in enumerate(stones):
    z = PLATFORM_TOP + h / 2.0
    material = {'left': 'Gazebo/Yellow', 'right': 'Gazebo/Blue'}.get(kind, 'Gazebo/Grey')
    parts.append(f"""        <model name="stone_{k}">
            <static>true</static>
            <pose>{x} {y} {z:.3f} 0 0 0</pose>
            <link name="link">
                <collision name="c"><geometry><cylinder><radius>{r}</radius><length>{h}</length></cylinder></geometry></collision>
                <visual name="v"><geometry><cylinder><radius>{r}</radius><length>{h}</length></cylinder></geometry>
                    <material><script><name>{material}</name><uri>file://media/materials/scripts/gazebo.material</uri></script></material>
                </visual>
            </link>
        </model>""")

world = f"""<?xml version="1.0" ?>
<sdf version="1.5">
    <world name="default">
        <physics type="ode">
            <max_step_size>0.001</max_step_size>
            <real_time_update_rate>1000</real_time_update_rate>
        </physics>
        <include><uri>model://sun</uri></include>
        <include><uri>model://ground_plane</uri></include>

{os.linesep.join(parts)}
    </world>
</sdf>
"""
open(os.path.join(HERE, 'stones.world'), 'w').write(world)


def min_edge_gap(row):
    return min(math.hypot(a[0] - b[0], a[1] - b[1]) - a[2] - b[2] for a, b in zip(row, row[1:]))


lateral_gap = min(math.hypot(l[0] - r[0], l[1] - r[1]) - l[2] - r[2] for l, r in zip(left, right))
print(f'wrote stones.world and stones.csv: {len(left)} left + {len(right)} right route stones, '
      f'{len(decoys)} decoys ({attempts} attempts)')
print(f'forward gap (left row): {min_edge_gap(left):+.3f} m, (right row): {min_edge_gap(right):+.3f} m; '
      f'left/right lateral gap: {lateral_gap:+.3f} m')
print(f'route x: {PATH_X0:.2f} -> {STEP_X:.2f}, centreline amplitude {PATH_AMP:.2f} m')
