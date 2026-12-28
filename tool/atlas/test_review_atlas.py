"""Offline publisher regression tests. Run with python3 -m unittest discover -s tool/atlas."""
import json
from pathlib import Path
import tempfile
import unittest

from PIL import Image

from review_atlas import package, portable, prepare


def sample():
    return {
        'project': 'harbour', 'title': 'Le Port', 'hours': [8, 19],
        'size': [9, 7], 'window': [90, 42], 'kinds': ['Bois', 'Mer'],
        'regions': {'Baie': [0, -4]},
        'maps': [
            dict(id='pier', title='Jetée', x=0, y=0, w=33, h=4, region='Baie',
                 cells=[0, 1, 6] * 44, doors=[[2, 0, 'inn', 0, 1]]),
            dict(id='beach', title='Plage', x=33, y=-1, w=5, h=5, cells=[0] * 25),
            dict(id='inn', title='Auberge', w=2, h=2, cells=[0, 0, 1, 0]),
        ],
        'seams': [['pier', 'right', 0, 3, 'beach', 1]],
    }


def render(folder):
    data = sample()
    (folder / 'catalog.json').write_text(json.dumps(data))
    for hour in data['hours']:
        for m in data['maps']:
            size = (m['w'] * data['size'][0], m['h'] * data['size'][1])
            Image.new('RGB', size, (0, hour, 60)).save(folder / f"{m['id']}-{hour}.png")
        for side in ('pier', 'beach'):
            Image.new('RGB', tuple(data['window']), (hour, 80, 60)).save(folder / f'edge-0-{side}-{hour}.png')


def read(folder):
    return json.loads((folder / 'atlas.js').read_text().removeprefix('window.ATLAS='))


class ReviewAtlasTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.frames = Path(temporary.name)
        self.out = self.frames / 'out'
        render(self.frames)

    def test_dimensions_and_embedded_images(self):
        package(self.frames, self.out, 'A')
        data = read(self.out)
        digest = data['maps'][0]['images'][0]
        with Image.open(self.out / 'tiles' / digest / '1-0.webp') as edge:
            self.assertEqual(edge.size, (9, 28))
        portable(self.out)
        html = (self.out / 'Atlas-portable.html').read_text()
        self.assertNotIn('<script src=', html)
        self.assertIn(f'tiles/{digest}/medium.webp', html)
        for key in data['crossings'][0]:
            self.assertIn(f'tiles/{key}/0-0.webp', html)

    def test_partial_update_preserves_previous_and_reuses_unselected_images(self):
        package(self.frames, self.out, 'A')
        before = read(self.out)
        for path in self.frames.glob('*.png'):
            if not path.name.startswith('inn-'):
                path.unlink()
        Image.new('RGB', (18, 14), (120, 45, 80)).save(self.frames / 'inn-8.png')
        new = self.frames / 'new'
        package(self.frames, new, 'B', self.out, ['inn'])
        after = read(new)
        self.assertEqual(after['before'], 'A')
        self.assertEqual(before['crossings'], after['crossings'])
        for old, current in zip(before['maps'], after['maps']):
            self.assertEqual(current['previous'], old['images'])
            self.assertEqual(current['images'] != old['images'], current['id'] == 'inn')
        # A failed capture must never silently show a stale image as new.
        (self.frames / 'inn-8.png').unlink()
        with self.assertRaises(ValueError):
            package(self.frames, new, 'C', new, ['inn'])
        self.assertEqual(read(new), after)

    def test_rejects_bad_geometry_cells_and_identifiers(self):
        for changes in (dict(x=32), dict(y=0), dict(cells=[3] * 25), dict(id='../elsewhere'),
                        dict(doors=[[0, 1, 'inn', 2, 0]])):
            with self.subTest(changes=changes):
                data = sample()
                data['maps'][1].update(changes)
                with self.assertRaises(ValueError):
                    prepare(data)

    def test_wrong_project_and_missing_camera_are_rejected(self):
        package(self.frames, self.out, 'A')
        data = sample()
        data['project'] = 'another'
        (self.frames / 'catalog.json').write_text(json.dumps(data))
        with self.assertRaises(ValueError):
            package(self.frames, self.out, 'B', self.out)
        (self.frames / 'edge-0-pier-8.png').unlink()
        with self.assertRaises(ValueError):
            package(self.frames, self.out, 'B')
        self.assertEqual(read(self.out)['label'], 'A')
