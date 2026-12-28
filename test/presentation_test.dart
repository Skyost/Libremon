import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Image;
import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';

CombatantState hp(int health, {List<int> stages = const [0, 0], Object? status}) => (health: health, maxHealth: 100, stages: stages, status: status);

void main() {
  group('Combat poses', () {
    test('A hit recoils, then settles', () {
      final CombatPose<String> pose = CombatPose('a', hp(100));
      expect(pose.impact, 0);
      expect(pose.observe(hp(60)), isFalse);
      pose.tick(.13);
      expect(pose.impact, greaterThan(.5));
      pose.tick(.3);
      expect(pose.impact, 0);
      expect(pose.faint, 0);
    });

    test('Stat changes, statuses and faints are told apart', () {
      final CombatPose<String> pose = CombatPose('a', hp(50));
      pose.observe(hp(50, stages: [1, -1]));
      expect((pose.up, pose.down), (true, true));
      pose.observe(hp(50, stages: [1, -1], status: 'sleep'));
      expect(pose.currentStatus, 'sleep');
      expect(pose.statusAge, 0);
      expect(pose.observe(hp(0, stages: [1, -1], status: 'sleep')), isTrue);
      pose.tick(1);
      expect(pose.faint, 1);
    });

    test('A stage swaps combatants and withdraws the one still standing', () {
      final stage = CombatStage<String>(intro: .2);
      final Map<String, CombatantState> state = {'a': hp(100), 'b': hp(100), 'c': hp(0)};
      stage.sync({0: 'a'}, (c) => state[c]!);
      expect(stage.revealing, isTrue);
      stage.tick(.3);
      expect(stage.revealing, isFalse);
      stage.sync({0: 'b'}, (c) => state[c]!);
      expect(stage.slots[0]!.outgoing, 'a');
      stage.tick(.3);
      expect(stage.slots[0]!.outgoing, isNull);
      state['b'] = hp(0);
      expect(stage.sync({0: 'b'}, (c) => state[c]!), ['b']);
      expect(CombatPose('c', state['c']!).fellOnEntry, isTrue);
    });
  });

  test('The screen stack keeps each cursor and never closes its root', () {
    final changes = <(String, String)>[];
    final ScreenStack<String> screens = ScreenStack('field', onChange: (a, b) => changes.add((a, b)));
    screens
      ..push('menu')
      ..navigate(3, 5)
      ..push('team')
      ..navigate(-1, 4);
    expect(screens.selection, 3);
    screens.pop();
    expect((screens.current, screens.selection), ('menu', 3));
    screens.popToRoot();
    expect(screens.pop(), isFalse);
    expect(changes.last, ('menu', 'field'));
    expect(screens.depth, 1);
  });

  group('Localisation', () {
    final en = Catalog.fromJson('en', '''
      {"coins": "{count, plural, =0 {No coins} one {# coin} other {# coins}}",
       "keeper": {"hello": "Hello, {name}!", "pages": ["Line one.", "Line {n}."]},
       "found": "{hero} found {item}. {gender, select, female {She} male {He} other {They}} kept it.",
       "only": "Only in English"}''');
    final fr = Catalog.fromJson('fr', '''
      {"coins": "{count, plural, =0 {Aucune pièce} one {# pièce} other {# pièces}}",
       "keeper": {"hello": "Bonjour, {name} !"},
       "found": "{gender, select, female {Elle a} other {Il a}} trouvé {item} !",
       "braces": "{{littéral}}"}''');
    final l10n = Localizer([en, fr], locale: 'fr-CA');

    test('Plurals follow the rules of the language', () {
      expect(l10n('coins', {'count': 0}), 'Aucune pièce');
      expect(l10n('coins', {'count': 1.5}), '1.5 pièce');
      expect(l10n('coins', {'count': 2}), '2 pièces');
      l10n.locale = 'en';
      expect(l10n('coins', {'count': 1}), '1 coin');
      expect(l10n('coins', {'count': 0}), 'No coins');
      l10n.locale = 'fr-CA';
    });

    test('Variables, select, French spacing and fallbacks', () {
      expect(l10n('keeper.hello', {'name': 'Ana'}), 'Bonjour, Ana\u00a0!');
      expect(l10n('found', {'gender': _Gender.female, 'item': 'une baie'}), 'Elle a trouvé une baie\u00a0!');
      expect(l10n('only'), 'Only in English');
      expect(l10n.pages('keeper.pages', {'n': 2}), ['Line one.', 'Line 2.']);
      expect(l10n('braces'), '{littéral}');
      expect(l10n('nope'), '[nope]');
      expect(l10n('keeper.hello'), 'Bonjour, {name}\u00a0!');
      expect(l10n.missing('fr'), unorderedEquals(['keeper.pages', 'only']));
    });

    test('Syntax errors are reported with their key', () {
      expect(() => Message.parse('{n, plural, one {x}}'), throwsA(isA<MessageFormatException>()));
      expect(() => Message.parse('{n, unknown, other {x}}'), throwsA(isA<MessageFormatException>()));
      expect(Catalog('en', {'bad': '{oops', 'good': 'ok'}).validate().keys, ['bad']);
      expect(Message.parse('{a} {b, select, x {{c}} other {}}').arguments, {'a', 'b', 'c'});
    });

    test('Slavic plurals', () {
      final ru = Localizer([
        Catalog('ru', {'n': '{n, plural, one {# one} few {# few} many {# many} other {# other}}'}),
      ], locale: 'ru');
      expect([1, 3, 5, 11, 22].map((n) => ru('n', {'n': n})), ['1 one', '3 few', '5 many', '11 many', '22 few']);
    });
  });

  testWidgets('The pulsing prompt fades between its bounds', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: PulsingPrompt(child: Text('Enter')),
      ),
    );
    final FadeTransition fade = tester.widget<FadeTransition>(find.byType(FadeTransition));
    expect(fade.opacity.value, closeTo(.68, .01));
    await tester.pump(const Duration(milliseconds: 490));
    expect(fade.opacity.value, closeTo(.84, .02));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Contact sheets, CSV and image differences', (tester) async {
    await tester.runAsync(() async {
      Future<Image> square(Color c) => renderToImage(const Size(20, 10), (canvas, size) => canvas.drawRect(Offset.zero & size, Paint()..color = c));
      const sheet = ContactSheet(columns: 2, rows: 1, cell: Size(40, 20), label: 10);
      final List<SheetPage> pages = await sheet.build(
        ['red', 'blue', 'green'],
        (name) async => (caption: name, image: await square(const Color(0xffff0000)), columns: [name.length]),
      );
      expect(pages.map((p) => p.number), [1, 2]);
      expect(pages.first.png.sublist(1, 4), 'PNG'.codeUnits);
      expect(pages.last.rows, [
        [2, 1, 'green', 5],
      ]);
      expect(
        toCsv(
          ['a', 'b'],
          [
            ['x,y', 'say "hi"'],
          ],
        ),
        'a,b\n"x,y","say ""hi"""',
      );
      final Image a = await square(const Color(0xffff0000));
      final Image b = await square(const Color(0xffff0000));
      final Image c = await square(const Color(0xff0000ff));
      expect(await imageDifference(a, b), 0);
      expect(await imageDifference(a, c), 1);
      expect(ShaderProbe.fileName('rain / snow', .75), 'rain_snow-0.75.png');
    });
  });

  test('The cave atmosphere paints without shaders and sets the light level', () {
    final map = FieldMap.parse(['#####', '#...#', '#.~~#', '#####'], {'#': Surface.wall, '.': Surface.floor, '~': Surface.water});
    final ambience = Ambience()..hour = 12;
    final lighting = LightingPass(ambience);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    for (final CaveParticles particles in CaveParticles.values) {
      CaveAtmosphere().paint(
        canvas,
        map,
        CaveStyle(particles: particles, mist: .3, daylight: true),
        ambience,
        time: 1.3,
        visible: const Rect.fromLTWH(0, 0, 160, 128),
        lighting: lighting,
      );
    }
    recorder.endRecording().dispose();
    expect(lighting.outside, isFalse);
    expect(lighting.roomDay, closeTo(.6 * .6 + .6 * .75 * ambience.day, 1e-9));
    expect(lighting.mist, .3);
  });

  test('Key events reach a ScreenStack through menu actions', () {
    expect(menuKey(LogicalKeyboardKey.escape), MenuAction.cancel);
  });
}

enum _Gender { female }
