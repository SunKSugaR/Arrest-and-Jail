"""Geometry contracts against the actual script and authored wall/fixture data."""
import json
import math
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


class NavigationGeometry(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.proxies = {p['name']: p for p in json.loads(
            (ROOT/'assets/prison_cell/manifest.json').read_text())['collision_proxies']}
        source = (ROOT/'r6/scripts/ArrestAndJail/PrisonNavigation.reds').read_text()
        cls.walls = [tuple(map(float, args.split(','))) for args in
                     re.findall(r'this\.AddWall\(([-\d.,\s]+)\)', source)]
        cls.radius = float(re.search(r'let radius = ([\d.]+);', source)[1])
        cls.spacing = float(re.search(r'CeilF\(\(length - 2.0 \* radius\) / ([\d.]+)\)', source)[1])
        cls.circles = []
        for x, y, dx, dy, length, height in cls.walls:
            steps = math.ceil((length-2*cls.radius)/cls.spacing)
            for i in range(steps+1):
                offset = -length/2+cls.radius+(length-2*cls.radius)*i/steps
                cls.circles.append((x+dx*offset, y+dy*offset))

    def test_all_full_height_walls_match_authored_collision(self):
        expected = []
        for name, p in self.proxies.items():
            if name.startswith('COL_Wall_') and p['size_m'][2] > 3:
                x, y, z = p['center_blender_m']
                sx, sy, sz = p['size_m']
                self.assertAlmostEqual(z-sz/2, 0)
                expected.append((x,y,1.0 if sx>sy else 0.0,1.0 if sy>sx else 0.0,max(sx,sy),sz))
        self.assertEqual(len(expected), 5)
        self.assertCountEqual(self.walls, expected)

    def test_wall_coverage_and_open_doorway(self):
        self.assertLessEqual(len(self.circles), 100)
        # At the widest gap between cylinders, cover the full wall thickness.
        self.assertGreater(math.sqrt(self.radius**2-(self.spacing/2)**2), .14)
        # Every point in the full 1.5 m doorway remains outside our obstacles.
        for x,y in self.circles:
            nearest_x = max(-.75, min(.75, x))
            nearest_y = max(-2.9, min(-2.4, y))
            self.assertGreaterEqual(math.hypot(x-nearest_x,y-nearest_y)+1e-6,self.radius)

    def test_bed_exit_and_interaction_clearance(self):
        for px,py in ((-1,.9),(-1.3,.88),(0,-1.72),(0,.1)):
            self.assertTrue(all(math.hypot(x-px,y-py)>self.radius+.35 for x,y in self.circles))

    def test_shelf_has_exact_solid_proxy(self):
        p = self.proxies['COL_Rear_Shelf']
        for actual, expected in zip(p['center_blender_m'],(.05,2.17,1.12)):
            self.assertAlmostEqual(actual,expected,places=5)
        for actual, expected in zip(p['size_m'],(1.3,.55,.07)):
            self.assertAlmostEqual(actual,expected,places=5)
        self.assertIsNone(p['moving_with'])


if __name__ == '__main__':
    unittest.main()
