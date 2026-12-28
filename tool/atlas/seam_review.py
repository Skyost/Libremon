"""Compare lossless camera shots, never the clipped edges of the world plates."""
import base64
import re

from PIL import Image, ImageChops


def validate_review(review, maps):
    """Optional game-defined byte planes. Zero is transparent in each layer."""
    if not isinstance(review, dict):
        raise ValueError('Invalid review data')
    names = set()
    for layer in review.get('layers', []):
        name = layer['name']
        palette = layer['colors']
        if not name or name in names or not 1 <= len(palette) <= 255:
            raise ValueError('Invalid review layer')
        names.add(name)
        for label, color in palette:
            if not label or not re.fullmatch('#[0-9a-fA-F]{6}', color):
                raise ValueError('Invalid review palette')
        for key, encoded in layer['grids'].items():
            grid = base64.b64decode(encoded, validate=True)
            if (key not in maps or len(grid) != maps[key]['w'] * maps[key]['h']
                    or max(grid) > len(palette)):
                raise ValueError(f'Invalid review grid for {key}')
    for key, x, y, rule, detail, error in review.get('findings', []):
        if (key not in maps or not isinstance(x, int) or not isinstance(y, int)
                or not 0 <= x < maps[key]['w'] or not 0 <= y < maps[key]['h']
                or not rule or not detail or not isinstance(error, bool)):
            raise ValueError(f'Invalid review point for {key}')


def compare_pair(left, right, threshold):
    """Return a sparse overlay of dense changes, in original camera pixels."""
    if left.size != right.size:
        raise ValueError('Camera dimensions differ')
    width, height = left.size
    r, g, b = ImageChops.difference(left.convert('RGB'), right.convert('RGB')).split()
    delta = ImageChops.lighter(r, ImageChops.lighter(g, b))
    mask = delta.point(lambda value: 255 if value >= threshold else 0)
    # A few animated pixels, dithering and isolated highlights do not make a patch.
    step = min(8, width, height)
    cols, rows = (width + step - 1) // step, (height + step - 1) // step
    blocks = Image.new('L', (cols * step, rows * step))
    blocks.paste(mask)
    density = blocks.resize((cols, rows), Image.Resampling.BOX)
    marks = []
    for y in range(rows):
        start = None
        for x in range(cols + 1):
            if x < cols and density.getpixel((x, y)) >= 51:
                if start is None:
                    start = x
            elif start is not None:
                marks.append([start * step, y * step, min(width, x * step) - start * step,
                              min(step, height - y * step)])
                start = None
    return dict(pixels=mask.histogram()[255], marks=marks), mask


def compare_crossing(tiles, shots, size, seam):
    """Compare A/B at each hour and score changes that persist at both hours."""
    views, masks = [], []
    for i, threshold in enumerate((24, 14)):
        with Image.open(tiles / shots[i] / '0-0.webp') as a, Image.open(tiles / shots[i+2] / '0-0.webp') as b:
            view, mask = compare_pair(a, b, threshold)
        views.append(view)
        masks.append(mask)
    common = ImageChops.darker(*masks)
    w, h = common.size
    # Give the passage priority over unrelated changes at the edge of the frame.
    lanes = seam[3] - seam[2] + 1
    dx, dy = (4, lanes + 4) if seam[1] in ('left', 'right') else (lanes + 4, 4)
    rx, ry = min(w, dx * size[0]), min(h, dy * size[1])
    x, y = (w - rx) // 2, (h - ry) // 2
    centre = common.crop((x, y, x + rx, y + ry)).histogram()[255]
    persistent = common.histogram()[255]
    cell = size[0] * size[1]
    # A large change confined to a single lighting pass still merits review.
    dense = max(sum(dx * dy for _, _, dx, dy in v['marks']) for v in views)
    score = max(centre * 4, persistent, dense / 8) / cell
    return dict(views=views, persistent=persistent, centre=centre,
                score=round(score, 3), review=score >= 1)


def shadow_grid(light, plain, grid, receivers):
    """Classify the pixels actually darkened by the shadow pass by support."""
    if light.size != plain.size or len(receivers) != grid[0] * grid[1]:
        raise ValueError('Shadow pass does not match the surface grid')
    shade = ImageChops.subtract(plain.convert('L'), light.convert('L'))
    mask = shade.point(lambda value: 255 if value >= 12 else 0)
    coverage = mask.resize(grid, Image.Resampling.BOX).tobytes()
    # Ignore tiny penumbrae. One tenth of the cell must be in shade.
    return bytes(surface if k >= 26 else 0 for k, surface in zip(coverage, receivers))


def add_shadows(data, frames, selected, previous):
    """Optional unshaded daylight pass. Never mix night or historical shots."""
    review = data.get('review', {})
    receivers = review.pop('receivers', None)
    if receivers is None:
        return
    grids = {}
    areas = {m['id']: m for m in data['maps']}
    prior = next((p['grids'] for p in previous.get('review', {}).get('layers', [])
                  if p['name'] == 'Ombres'), {})
    for key, encoded in receivers.items():
        if key not in areas:
            raise ValueError(f'Unknown shadow receiver {key}')
        m = areas[key]
        grid = (m['w'], m['h'])
        plain = frames / f'shadow-{key}.png'
        if selected and key not in selected and not plain.exists():
            if key in prior:
                grids[key] = prior[key]
            continue
        with Image.open(frames / f"{key}-{data['hours'][0]}.png") as day, Image.open(plain) as bare:
            pixels = shadow_grid(day, bare, grid, base64.b64decode(encoded, validate=True))
        grids[key] = base64.b64encode(pixels).decode('ascii')
    layer = dict(name='Ombres', grids=grids,
                 colors=[['Sol', '#9576ee'], ['Eau', '#48cbe6'],
                         ['Paroi', '#fb995c'], ['Bois', '#eac558']])
    review.setdefault('layers', []).append(layer)
    validate_review(review, areas)
