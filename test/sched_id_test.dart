import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/state/app_state.dart';

void main() {
  test('Sched ID must be exactly 5 numbers', () {
    final state = AppStateController();
    expect(state.validateSchedId('12345'), isNull);
    expect(state.validateSchedId(' 12345 '), isNull);
    expect(state.validateSchedId('1234'), isNotNull);
    expect(state.validateSchedId('123456'), isNotNull);
    expect(state.validateSchedId('12a45'), isNotNull);
    expect(state.validateSchedId(''), isNotNull);
  });
}
