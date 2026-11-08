// §7x (owner 2026-11-05): the Home header connection badge — the pure parts.
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/owner_screens/widgets/home/status_indicators/connection_badge.dart';

void main() {
  // O118: §7z changed `reachable: bool` to `probe: ProbeResult`.
  test('no network at all -> none (even if a probe said yes)', () {
    for (final probe in ProbeResult.values) {
      expect(decideNetStatus(hasNetwork: false, probe: probe), NetStatus.none);
    }
  });

  test('network listed but the request fails at once (data off) -> none', () {
    expect(
      decideNetStatus(hasNetwork: true, probe: ProbeResult.noRoute),
      NetStatus.none,
    );
  });

  test('network but the internet does not answer -> connecting', () {
    expect(
      decideNetStatus(hasNetwork: true, probe: ProbeResult.noAnswer),
      NetStatus.connecting,
    );
  });

  test('network and the internet answers -> connected', () {
    expect(
      decideNetStatus(hasNetwork: true, probe: ProbeResult.ok),
      NetStatus.connected,
    );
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
