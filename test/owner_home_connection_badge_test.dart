// §7x (owner 2026-11-05): the Home header connection badge — the pure parts.
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/owner_screens/widgets/home/status_indicators/connection_badge.dart';

void main() {
  test('no network at all -> none (even if a probe said yes)', () {
    expect(decideNetStatus(hasNetwork: false, reachable: false), NetStatus.none);
    expect(decideNetStatus(hasNetwork: false, reachable: true), NetStatus.none);
  });

  test('network but the internet does not answer -> connecting', () {
    expect(decideNetStatus(hasNetwork: true, reachable: false), NetStatus.connecting);
  });

  test('network and the internet answers -> connected', () {
    expect(decideNetStatus(hasNetwork: true, reachable: true), NetStatus.connected);
  });

  test('labels: both languages; unknown shows nothing', () {
    expect(netStatusLabel(NetStatus.none, isAmharic: true), 'ኢንተርኔት የለም');
    expect(netStatusLabel(NetStatus.none, isAmharic: false), 'No internet');
    expect(netStatusLabel(NetStatus.connecting, isAmharic: true), 'በመገናኘት ላይ…');
    expect(netStatusLabel(NetStatus.connecting, isAmharic: false), 'Connecting…');
    expect(netStatusLabel(NetStatus.connected, isAmharic: true), 'ተገናኝቷል');
    expect(netStatusLabel(NetStatus.connected, isAmharic: false), 'Connected');
    expect(netStatusLabel(NetStatus.unknown, isAmharic: true), '');
  });
}
