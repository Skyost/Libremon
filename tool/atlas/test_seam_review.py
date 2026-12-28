"""Visual differences are advisory. Invalid geometry remains a build error."""
import base64
import json
from pathlib import Path
import tempfile
import unittest

from PIL import Image, ImageDraw

from review_atlas import package
from seam_review import compare_pair, shadow_grid, validate_review
from test_review_atlas import read, render


class SeamReviewTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.frames = Path(tmp.name)
        self.output = self.frames / 'out'
        render(self.frames)

    def test_comparison_uses_same_hour_and_persists_in_partial_builds(self):
        package(self.frames, self.output, 'Before')
        self.assertFalse(read(self.output)['comparisons'][0]['review'])
        for hour in (8, 19):
            path = self.frames / f'edge-0-pier-{hour}.png'
            with Image.open(path) as src:
                image = src.copy()
            ImageDraw.Draw(image).rectangle((32, 8, 47, 23), fill='red')
            image.save(path)
        package(self.frames, self.output, 'Changed')
        finding = read(self.output)['comparisons'][0]
        self.assertTrue(finding['review'])
        self.assertEqual(finding['persistent'], 256)
        self.assertEqual(finding['centre'], 256)
        self.assertEqual(finding['views'][0]['marks'], [[32, 8, 16, 8], [32, 16, 16, 8]])
        for path in self.frames.glob('edge-*.png'):
            path.unlink()
        package(self.frames, self.output, 'Other room', self.output, ['inn'])
        self.assertEqual(read(self.output)['comparisons'][0], finding)

    def test_isolated_pixel_and_lighting_noise_do_not_form_a_patch(self):
        image = Image.new('RGB', (40, 35), (15, 15, 15))
        other = Image.new('RGB', image.size, (14, 16, 16))
        other.putpixel((15, 28), (245, 0, 0))
        result, _ = compare_pair(image, other, 24)
        self.assertEqual(result, {'marks': [], 'pixels': 1})
        with self.assertRaises(ValueError):
            compare_pair(image, other.crop((0, 0, 5, 6)), 24)

    def test_shadow_only_counts_darkening_on_the_actual_support(self):
        plain = Image.new('L', (32, 16), 150)
        day = plain.copy()
        draw = ImageDraw.Draw(day)
        draw.rectangle((0, 0, 15, 15), fill=105)
        draw.rectangle((16, 0, 31, 15), fill=240)
        self.assertEqual(shadow_grid(day, plain, (2, 1), bytes([4, 2])), bytes([4, 0]))
        with self.assertRaises(ValueError):
            shadow_grid(day, plain, (2, 2), bytes([3]))

    def test_shadow_plane_and_overlay_validation(self):
        payload = {'receivers': {'beach': base64.b64encode(bytes([2] * 25)).decode()}}
        (self.frames / 'diagnostics.json').write_text(json.dumps(payload))
        Image.new('RGB', (45, 35), 'white').save(self.frames / 'shadow-beach.png')
        package(self.frames, self.output, 'Shadows')
        plane = read(self.output)['review']['layers'][0]
        self.assertEqual(plane['name'], 'Ombres')
        self.assertEqual(base64.b64decode(plane['grids']['beach']), bytes([2] * 25))
        (self.frames / 'shadow-beach.png').unlink()
        package(self.frames, self.output, 'Inn', self.output, ['inn'])
        self.assertEqual(plane, read(self.output)['review']['layers'][0])
        maps = {'beach': {'w': 5, 'h': 5}}
        with self.assertRaises(ValueError):
            validate_review({'findings': [['beach', 5, 1, 'cell', 'outside', False]]}, maps)
        for bad in (b'', bytes([0] * 24), bytes([5] * 25)):
            plane['grids']['beach'] = base64.b64encode(bad).decode()
            with self.assertRaises(ValueError):
                validate_review({'layers': [plane]}, maps)
