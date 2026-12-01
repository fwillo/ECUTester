part of '../../main.dart';

class UartSelectionScreen extends StatefulWidget {
  const UartSelectionScreen({super.key, required this.serialService});

  final SerialService serialService;

  @override
  State<UartSelectionScreen> createState() => _UartSelectionScreenState();
}

class _UartSelectionScreenState extends State<UartSelectionScreen> {
  var _ports = <SerialPortInfo>[];
  var _loading = true;
  var _connectingPort = '';
  var _infiniteRun = false;
  String? _error;
  Timer? _pollTimer;
  var _polling = false;

  /// Ports already connected or tried automatically. A port is only tried
  /// again after it disappeared from the list (ECU unplugged), so returning
  /// from a test does not reconnect at once and a non-working port is not
  /// retried every second.
  final _autoConnectHandled = <String>{};

  @override
  void initState() {
    super.initState();
    _refreshPorts();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _pollPorts(),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  /// Updates the port list in the background, without the loading spinner.
  /// Skipped while connecting or while a test page is open on top.
  Future<void> _pollPorts() async {
    if (_polling ||
        _loading ||
        _connectingPort.isNotEmpty ||
        !(ModalRoute.of(context)?.isCurrent ?? false)) {
      return;
    }
    _polling = true;
    try {
      final ports = await widget.serialService.listPorts();
      if (!mounted || _connectingPort.isNotEmpty) return;
      setState(() {
        _ports = ports;
        _error = null;
      });
      unawaited(_autoConnect());
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      _polling = false;
    }
  }

  /// Connects to the first listed port that answers; ports that do not
  /// answer are skipped and the next one is tried.
  Future<void> _autoConnect() async {
    _autoConnectHandled.removeWhere(
      (name) => !_ports.any((port) => port.name == name),
    );
    final failed = <String>[];
    for (final port in List.of(_ports)) {
      if (!mounted ||
          _connectingPort.isNotEmpty ||
          !(ModalRoute.of(context)?.isCurrent ?? false)) {
        return;
      }
      if (!_autoConnectHandled.add(port.name)) continue;
      if (await _connect(port, automatic: true)) return;
      failed.add(port.name);
    }
    if (failed.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No ECU answered on ${failed.join(', ')}. '
            'Tap a port to try it again.',
          ),
        ),
      );
    }
  }

  Future<void> _refreshPorts() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final ports = await widget.serialService.listPorts();
      if (!mounted) return;
      setState(() => _ports = ports);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
    if (mounted) unawaited(_autoConnect());
  }

  /// Opens [port], checks that the ECU answers and starts the test. Returns
  /// false if the port could not be opened or nothing answered. Errors are
  /// only shown for ports the operator tapped; [_autoConnect] reports its own.
  Future<bool> _connect(SerialPortInfo port, {bool automatic = false}) async {
    setState(() => _connectingPort = port.name);
    try {
      final connection = await widget.serialService.connect(port.name);
      if (!await probeEcuConnection(connection)) {
        connection.dispose();
        if (!automatic && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('No ECU answered on ${port.name}.')),
          );
        }
        return false;
      }
      if (!mounted) {
        connection.dispose();
        return false;
      }
      _autoConnectHandled.add(port.name);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DataCollectionScreen(
            serialService: widget.serialService,
            port: port,
            connection: connection,
            infinite: _infiniteRun,
          ),
        ),
      );
      return true;
    } catch (error) {
      _logSerial('Connecting to ${port.name} failed: $error');
      if (!automatic && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Connection failed: $error')));
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => _connectingPort = '');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('BremerECU Production Tester'),
        actions: [
          IconButton(
            tooltip: 'Refresh ports',
            onPressed: _loading ? null : _refreshPorts,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'UART Selection',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(width: 24),
                      InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () =>
                            setState(() => _infiniteRun = !_infiniteRun),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Checkbox(
                              value: _infiniteRun,
                              onChanged: (value) =>
                                  setState(() => _infiniteRun = value ?? false),
                            ),
                            const Text('Infinite run'),
                            const SizedBox(width: 8),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _infiniteRun
                        ? '115200 8N1 | 10 Hz sampling | continuous livedata without averaging or result'
                        : '115200 8N1 | 10 Hz sampling | $ecuFrameTarget-frame livedata test before final assembly',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 24),
                  Expanded(child: _buildPortList(context)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPortList(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return _EmptyState(
        icon: Icons.error_outline,
        title: 'Unable to list serial ports',
        message: _error!,
        action: FilledButton.icon(
          onPressed: _refreshPorts,
          icon: const Icon(Icons.refresh),
          label: const Text('Retry'),
        ),
      );
    }

    if (_ports.isEmpty) {
      return _EmptyState(
        icon: Icons.usb_off,
        title: 'No ECU UART found',
        message: 'Connect a BremerECU. It will automatically connect.',
        action: FilledButton.icon(
          onPressed: _refreshPorts,
          icon: const Icon(Icons.refresh),
          label: const Text('Refresh'),
        ),
      );
    }

    return ListView.separated(
      itemCount: _ports.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final port = _ports[index];
        final connecting = _connectingPort == port.name;
        return Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 12,
            ),
            leading: CircleAvatar(
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
              child: const Icon(Icons.settings_input_component),
            ),
            title: Text(
              port.name,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                [port.subtitle, port.chipLabel].whereType<String>().join('\n'),
              ),
            ),
            trailing: connecting
                ? const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  )
                : const Icon(Icons.chevron_right),
            onTap: _connectingPort.isEmpty ? () => _connect(port) : null,
          ),
        );
      },
    );
  }
}
