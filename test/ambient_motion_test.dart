import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/time.dart';

void main() {
  test('A gust reaches the next patch later, with bounded displacement', () {
    for (final double t in [0.0, 1.25, 187.4, 86400.0]) {
      final double start = AmbientMotion.wind(t, 3, 5);
      expect(start.abs(), lessThanOrEqualTo(1));
      expect(AmbientMotion.wind(t + .96, 7, 5), closeTo(start, 1e-9));
      expect(AmbientMotion.wind(t, 3, 5), start);
    }
  });

  test('Turbines stay continuous over long sessions and across time steps', () {
    for (final double time in [1.73, 36.0, 3600.0, 86400.0]) {
      final double angle = AmbientMotion.rotorTime(time, 4, 5);
      for (final double dt in [.001, .016, .2, 1.0]) {
        final double speed = (AmbientMotion.rotorTime(time + dt, 4, 5) - angle) / dt;
        expect(speed, inInclusiveRange(.52, 1.48));
      }
    }
  });

  test('Recurring events have a quiet interval and a reproducible phase', () {
    double? age(double t) => AmbientMotion.event(t, 10, 3, delay: 2);
    expect(age(0), isNull);
    expect(age(2), 0);
    expect(age(3.5), .5);
    expect(age(5), isNull);
    expect(age(1003.5), .5);
  });
}
