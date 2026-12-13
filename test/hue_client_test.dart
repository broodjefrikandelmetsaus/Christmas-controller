import 'package:flutter_test/flutter_test.dart';
import 'package:christmas_premium_hue/hue_client.dart';

void main() {
  test('the Christmas effect is restricted to the eight intended Hue lights', () {
    expect(
      HueClient.requiredLights.keys.toSet(),
      equals({'2', '7', '16', '18', '21', '27', '28', '29'}),
    );
  });

  test('smart plug IDs are not part of the Christmas light target set', () {
    expect(HueClient.requiredLights.containsKey('3'), isFalse);
    expect(HueClient.requiredLights.containsKey('22'), isFalse);
  });
}
