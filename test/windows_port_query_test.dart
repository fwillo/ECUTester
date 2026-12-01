import 'package:ecutester/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Output of: reg query HKLM\SYSTEM\CurrentControlSet\Enum\USB /s /v PortName
  const regOutput =
      '\r\n'
      r'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Enum\USB\VID_0483&PID_5740&MI_01\8&1A2B3C4D&0&0001\Device Parameters'
      '\r\n'
      '    PortName    REG_SZ    COM7\r\n'
      '\r\n'
      r'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Enum\USB\VID_0483&PID_5740\2058347A5642\Device Parameters'
      '\r\n'
      '    PortName    REG_SZ    COM12\r\n'
      '\r\n'
      r'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Enum\USB\VID_0483&PID_374B&MI_02\7&5E6F&0&0002\Device Parameters'
      '\r\n'
      '    PortName    REG_SZ    COM3\r\n'
      '\r\n'
      r'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Enum\USB\VID_0483&PID_57401\ABC\Device Parameters'
      '\r\n'
      '    PortName    REG_SZ    COM9\r\n'
      '\r\n'
      'End of search: 4 match(es) found.\r\n';

  test('finds the COM ports of the given VID/PID, including composite', () {
    expect(parseWindowsUsbPortNames(regOutput, 0x0483, 0x5740), [
      'COM12',
      'COM7',
    ]);
  });

  test('ignores other devices and returns nothing without a match', () {
    expect(parseWindowsUsbPortNames(regOutput, 0x0483, 0x374B), ['COM3']);
    expect(parseWindowsUsbPortNames(regOutput, 0x1234, 0x5678), isEmpty);
    expect(parseWindowsUsbPortNames('', 0x0483, 0x5740), isEmpty);
  });
}
