#!/usr/bin/env python3
"""Publish an offline review atlas from captured PNGs and a map catalogue."""
import argparse
import base64
import hashlib
import io
import json
from pathlib import Path
import shutil
import re
import tempfile
from datetime import datetime

from PIL import Image

if __package__:
    from .seam_review import add_shadows, compare_crossing, validate_review
else:
    from seam_review import add_shadows, compare_crossing, validate_review

HERE = Path(__file__).resolve().parent
CHUNK = 32  # Number of cells on each side of a full-resolution tile.
NAME = re.compile(r'[A-Za-z0-9_][A-Za-z0-9_-]*')


def prepare(data):
    """Validate the catalogue before resolving filenames or publishing it."""
    if not NAME.fullmatch(data['project']) or not data['title']:
        raise ValueError('Invalid project identifier')
    for key in ('size', 'window'):
        if len(data[key]) != 2 or not all(isinstance(n, int) and n > 0 for n in data[key]):
            raise ValueError(f'Invalid dimensions for {key}')
    hours = data['hours']
    if (len(hours) != 2 or len(set(hours)) != 2 or
            not all(isinstance(h, int) and 0 <= h < 24 for h in hours)):
        raise ValueError('Two distinct capture hours are required')
    if len(data['kinds']) > 64:
        raise ValueError('At most 64 terrain labels fit in the cell encoding')
    data['chunk'] = CHUNK
    maps = {m['id']: m for m in data['maps']}
    if len(maps) != len(data['maps']) or any(not NAME.fullmatch(k) for k in maps):
        raise ValueError('Invalid or duplicate map identifier')
    placed = []
    for i, m in enumerate(data['maps'], 1):
        m.setdefault('n', i)
        m.setdefault('code', m['id'])
        m.setdefault('doors', [])
        m.setdefault('type', 'Extérieur' if 'x' in m else 'Intérieur')
        if not m['title'] or m['w'] <= 0 or m['h'] <= 0 or len(m['cells']) != m['w'] * m['h']:
            raise ValueError(f"Invalid grid for {m['id']}")
        if any(c < 0 or c > 255 or c % 4 == 3 or c // 4 >= len(data['kinds']) for c in m['cells']):
            raise ValueError(f"Invalid terrain for {m['id']}")
        m['cells'] = base64.b64encode(bytes(m['cells'])).decode('ascii')
        if ('x' in m) != ('y' in m):
            raise ValueError(f"Incomplete origin for {m['id']}")
        if 'x' in m:
            for other in placed:
                if (m['x'] < other['x'] + other['w'] and other['x'] < m['x'] + m['w'] and
                        m['y'] < other['y'] + other['h'] and other['y'] < m['y'] + m['h']):
                    raise ValueError(f"Overlapping maps {m['id']} and {other['id']}")
            placed.append(m)
        for x, y, dst, u, v in m['doors']:
            if not (dst in maps and 0 <= x < m['w'] and 0 <= y < m['h'] and
                    0 <= u < maps[dst]['w'] and 0 <= v < maps[dst]['h']):
                raise ValueError(f"Invalid portal {m['id']} / {dst}")
    validate_review(data.get('review', {}), maps)
    if not placed:
        raise ValueError('An atlas needs at least one exterior map')
    opposite = dict(left='right', right='left', up='down', down='up')

    def edge(m, face, lane):
        return (m['x'] + {'left': 0, 'right': m['w']}.get(face, lane),
                m['y'] + {'up': 0, 'down': m['h']}.get(face, lane))

    for a, side, lo, hi, b, d in data['seams']:
        if a not in maps or b not in maps or side not in opposite:
            raise ValueError(f'Invalid seam {a} / {b}')
        left, right = maps[a], maps[b]
        axis = 'h' if side in ('left', 'right') else 'w'
        if not (0 <= lo <= hi < left[axis] and 0 <= lo + d <= hi + d < right[axis]):
            raise ValueError(f'Opening outside map bounds {a} / {b}')
        if 'x' not in left or 'x' not in right or edge(left, side, lo) != edge(right, opposite[side], lo+d):
            raise ValueError(f'Misaligned seam {a} / {b}')


def pyramid(src, dest, size, tile_size):
    """Deduplicate identical images across editions and lighting passes."""
    digest = hashlib.sha256(src.read_bytes()).hexdigest()[:24]
    folder = dest / digest
    with Image.open(src) as frame:
        if frame.size != size:
            raise ValueError(f'Unexpected image dimensions for {src}')
        if (folder / 'overview.webp').is_file():
            return digest
        folder.mkdir(exist_ok=True, parents=True)
        image = frame.convert('RGB')
    tw, th = tile_size
    for y in range(0, image.height, th):
        for x in range(0, image.width, tw):
            chunk = image.crop((x, y, min(image.width, x+tw), min(image.height, y+th)))
            chunk.save(folder / f'{x//tw}-{y//th}.webp', lossless=True, quality=0, method=0)
    for scale, name in [(3, 'medium'), (10, 'overview')]:
        reduced = image.resize((max(1, size[0]//scale), max(1, size[1]//scale)), Image.Resampling.LANCZOS)
        reduced.save(folder / f'{name}.webp', quality=89, method=2)
    return digest


def verify(data, tiles):
    """Validate all views, including files reused by an incremental build."""
    width, height = data['size']
    dimensions = {}
    for m in data['maps']:
        for key in m['images'] + m.get('previous', []):
            dimensions[key] = (m['w'] * width, m['h'] * height, width * CHUNK, height * CHUNK)
    if len(data['seams']) != len(data['crossings']):
        raise ValueError('Unexpected seam count')
    for shots in data['crossings']:
        if len(shots) != 4:
            raise ValueError('Missing seam shots')
        dimensions.update({key: tuple(data['window']) * 2 for key in shots})
    for key, (w, h, tw, th) in dimensions.items():
        expected = {'overview': (max(1, w // 10), max(1, h // 10)),
                    'medium': (max(1, w // 3), max(1, h // 3))}
        for x in range(0, w, tw):
            for y in range(0, h, th):
                expected[f'{x//tw}-{y//th}'] = (min(w-x, tw), min(h-y, th))
        for name, size in expected.items():
            path = tiles / key / f'{name}.webp'
            with Image.open(path) as image:
                if image.size != size:
                    raise ValueError(f'Invalid tile {path}')
                image.verify()


def package(frames, output, label, reference=None, selected=None):
    data = json.loads((frames / 'catalog.json').read_text())
    diagnostics = frames / 'diagnostics.json'
    if diagnostics.is_file():
        data['review'] = json.loads(diagnostics.read_text())
    prepare(data)
    width, height = data['size']
    window = tuple(data['window'])
    tiles = output / 'tiles'
    old = {}
    previous = {}
    if reference:
        previous = json.loads((reference / 'atlas.js').read_text().removeprefix('window.ATLAS='))
        if (previous.get('project', data['project']) != data['project'] or
                previous['size'] != data['size'] or
                previous.get('hours', data['hours']) != data['hours'] or
                previous.get('chunk', CHUNK) != CHUNK):
            raise ValueError('Incompatible reference atlas. Use a new output directory.')
        old = {m['id']: m for m in previous['maps']}
        data['before'] = previous['label']
        if selected and previous['seams'] != data['seams']:
            raise ValueError('Seams changed. Rebuild the complete atlas.')

    def reuse(digest):
        if not re.fullmatch('[a-f0-9]{24}', digest):
            raise ValueError('Invalid reference tile identifier')
        if reference != output and not (tiles / digest).exists():
            shutil.copytree(reference / 'tiles' / digest, tiles / digest)
        if not (tiles / digest / 'overview.webp').is_file():
            raise ValueError(f'Missing reference tile {digest}')
        return digest

    data['label'] = label
    for m in data['maps']:
        key = m['id']
        prev = old.get(key)
        comparable = prev and (m['w'], m['h']) == (prev['w'], prev['h'])
        if comparable:
            for digest in set(prev['images']):
                reuse(digest)
        images = []
        for i, hour in enumerate(data['hours']):
            src = frames / f'{key}-{hour}.png'
            if selected and key not in selected and not src.exists() and comparable:
                images.append(prev['images'][i])
                continue
            if not src.is_file():
                raise ValueError(f'Missing capture for {key} at {hour} h. Recapture this map.')
            images.append(pyramid(src, tiles, (width * m['w'], height * m['h']),
                                  (width * CHUNK, height * CHUNK)))
        m['images'] = images
        if comparable:
            m['previous'] = prev['images']
    # A crossing is a single camera frame. Never blend independently
    # projected treetops to manufacture a smooth transition.
    data['crossings'] = []
    for i, seam in enumerate(data['seams']):
        shots = []
        for side in (seam[0], seam[4]):
            for hour in data['hours']:
                src = frames / f'edge-{i}-{side}-{hour}.png'
                if src.is_file():
                    shots.append(pyramid(src, tiles, window, window))
                elif (reference and selected and seam[0] not in selected and seam[4] not in selected
                      and previous.get('window', data['window']) == data['window']):
                    shots.append(reuse(previous['crossings'][i][len(shots)]))
                else:
                    raise ValueError(f'Missing seam shot {src.name}')
        data['crossings'].append(shots)
    add_shadows(data, frames, selected, previous)
    data['comparisons'] = [
        compare_crossing(tiles, shots, data['size'], seam)
        for shots, seam in zip(data['crossings'], data['seams'])
    ]
    publish(data, output)


def publish(data, output):
    """Check every tile before replacing the browser entry point."""
    verify(data, output / 'tiles')
    for name in ('index.html', 'atlas.css', 'atlas-ui.js'):
        shutil.copy2(HERE / name, output / name)
    # A JS dataset can be opened via file:// without a web server or CORS.
    path = output / 'atlas.js'
    path.with_suffix('.tmp').write_text('window.ATLAS=' + json.dumps(data, ensure_ascii=False, separators=(',', ':')))
    path.with_suffix('.tmp').replace(path)
    print(f"{len(data['maps'])} maps · {len(data['seams'])} seams · {output / 'index.html'}")


def portable(output):
    """Single file for review away from the checkout, at one third resolution."""
    catalog = (output / 'atlas.js').read_text()
    data = json.loads(catalog.removeprefix('window.ATLAS='))
    editions = {key for m in data['maps'] for key in m['images'] + m.get('previous', [])}
    template = (HERE / 'index.html').read_text()
    template = template.replace('<link rel="stylesheet" href="atlas.css">',
                                '<style>' + (HERE / 'atlas.css').read_text() + '</style>')
    template = template.replace('<script src="atlas-ui.js"></script>',
                                '<script>' + (HERE / 'atlas-ui.js').read_text() + '</script>')
    left, right = template.split('<script src="atlas.js"></script>')
    path = output / 'Atlas-portable.html'
    with path.with_suffix('.tmp').open('w', encoding='utf-8') as html:
        html.write(left + '<script>' + catalog.replace('</', '<\\/') + ';window.PLATES={')
        for key in sorted(editions):
            for name in ('overview', 'medium'):
                tile = f'tiles/{key}/{name}.webp'
                encoded = base64.b64encode((output / tile).read_bytes()).decode('ascii')
                html.write(f'"{tile}":"data:image/webp;base64,{encoded}",')
        for key in sorted({k for shots in data['crossings'] for k in shots}):
            tile = f'tiles/{key}/0-0.webp'
            view = io.BytesIO()
            with Image.open(output / tile) as im:
                im.save(view, 'WEBP', quality=89, method=1)
            encoded = base64.b64encode(view.getvalue()).decode('ascii')
            html.write(f'"{tile}":"data:image/webp;base64,{encoded}",')
        html.write('}</script>' + right)
    path.with_suffix('.tmp').replace(path)
    print(path)


def main(default_output=Path('artifacts/atlas'), capture=None):
    """Games may supply capture(frames_path, selected_ids) for live builds."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, default=default_output)
    parser.add_argument('--frames', type=Path, help='Use previously captured PNGs and catalog.json')
    parser.add_argument('--reference', type=Path, help='Existing atlas to compare with')
    parser.add_argument('--label', default=datetime.now().strftime('%d/%m %H h %M'))
    parser.add_argument('--portable', action='store_true',
                        help='Create a standalone HTML preview (automatically refreshed if present)')
    parser.add_argument('--areas', nargs='+', help='Rebuild these map IDs and their direct neighbours')
    args = parser.parse_args()
    if not args.frames and capture is None:
        parser.error('Supply --frames or run the capture script in your game.')
    if not args.reference and (args.output / 'atlas.js').is_file():
        args.reference = args.output
    if args.areas:
        args.reference = args.reference or args.output
        if not (args.reference / 'atlas.js').exists():
            parser.error('Build a complete atlas before a targeted update.')
        prior = json.loads((args.reference / 'atlas.js').read_text().removeprefix('window.ATLAS='))
        targets = set(args.areas)
        unknown = targets - {m['id'] for m in prior['maps']}
        if unknown:
            parser.error('Unknown map IDs ' + ', '.join(sorted(unknown)))
        # A tree, building or shore can project onto the adjacent plate.
        adjacent = {k for a, _, _, _, b, _ in prior['seams']
                    if a in targets or b in targets for k in (a, b)}
        args.areas = sorted(targets | adjacent)
    work = args.output.resolve().parent
    work.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='atlas-build-', dir=work) as tmp:
        frames = args.frames or Path(tmp) / 'frames'
        if not args.frames:
            capture(frames, args.areas or [])
        package(frames, args.output.resolve(), args.label, args.reference and args.reference.resolve(), args.areas)
    if args.portable or (args.output / 'Atlas-portable.html').is_file():
        portable(args.output)


if __name__ == '__main__':
    main()
