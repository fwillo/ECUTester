part of '../../main.dart';

class TestResultScreen extends StatefulWidget {
  const TestResultScreen({
    super.key,
    required this.serialService,
    required this.port,
    required this.result,
    required this.startedAt,
    required this.completedAt,
  });

  final SerialService serialService;

  /// The tested port; "New Test" reconnects to it.
  final SerialPortInfo port;
  final TestResult result;
  final DateTime startedAt;
  final DateTime completedAt;

  @override
  State<TestResultScreen> createState() => _TestResultScreenState();
}

class _TestResultScreenState extends State<TestResultScreen> {
  late final Future<SavedTestLog> _saveLogFuture;
  var _reconnecting = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _saveLogFuture = TestLogWriter().save(
      device: widget.port.toLogDevice(),
      result: widget.result,
      startedAt: widget.startedAt,
      completedAt: widget.completedAt,
    );
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  /// Runs the same test again on the same port.
  Future<void> _rerunTest() async {
    setState(() => _reconnecting = true);
    try {
      final connection = await widget.serialService.connect(widget.port.name);
      if (!mounted) {
        connection.dispose();
        return;
      }
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => DataCollectionScreen(
            serialService: widget.serialService,
            port: widget.port,
            connection: connection,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _reconnecting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Connection to ${widget.port.name} failed: $error'),
        ),
      );
    }
  }

  void _openMainMenu() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) =>
            InitialProgrammingScreen(serialService: widget.serialService),
      ),
      (_) => false,
    );
  }

  /// The failure reasons with the measured average in bold. Built from the
  /// metrics (same wording as [TestResult.failureReasons]); falls back to the
  /// plain reasons when no values were measured.
  List<TextSpan> _failureReasonSpans() {
    final averages = widget.result.averages;
    if (averages.isEmpty) {
      return [
        for (final reason in widget.result.failureReasons)
          TextSpan(text: reason),
      ];
    }
    return [
      for (final metric in EcuMetric.values)
        if (averages[metric] case final average?
            when !metric.isPassing(average))
          TextSpan(
            children: [
              TextSpan(text: '${metric.label} average '),
              TextSpan(
                text: metric.format(average),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              TextSpan(text: ' outside ${metric.rangeLabel}'),
            ],
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final passed = widget.result.passed;
    final background = passed
        ? const Color(0xff087443)
        : const Color(0xffb42318);

    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.port.name,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
              // Centered while it fits; scrolls instead of overflowing on
              // small screens with many failure reasons.
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              passed ? Icons.check_circle : Icons.cancel,
                              color: Colors.white,
                              size: 112,
                            ),
                            const SizedBox(height: 24),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                passed ? 'PASS' : 'FAIL',
                                style: Theme.of(context).textTheme.displayLarge
                                    ?.copyWith(
                                      color: Colors.white,
                                      fontSize: 104,
                                      fontWeight: FontWeight.w900,
                                    ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              '${widget.result.frames.length} frames collected',
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(color: Colors.white),
                            ),
                            const SizedBox(height: 10),
                            _LogSaveStatus(saveLogFuture: _saveLogFuture),
                            const SizedBox(height: 28),
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 16,
                              runSpacing: 12,
                              children: [
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: background,
                                    disabledBackgroundColor: Colors.white70,
                                    disabledForegroundColor: background,
                                    elevation: 6,
                                    shadowColor: Colors.black54,
                                    minimumSize: const Size(280, 64),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 36,
                                    ),
                                    iconSize: 28,
                                    textStyle: Theme.of(context)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  onPressed: _reconnecting ? null : _rerunTest,
                                  icon: _reconnecting
                                      ? SizedBox.square(
                                          dimension: 24,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 3,
                                            color: background,
                                          ),
                                        )
                                      : const Icon(Icons.replay),
                                  label: const Text('New Test'),
                                ),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    side: const BorderSide(
                                      color: Colors.white70,
                                      width: 1.5,
                                    ),
                                    minimumSize: const Size(0, 64),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 28,
                                    ),
                                    iconSize: 24,
                                    textStyle: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  onPressed: _reconnecting
                                      ? null
                                      : _openMainMenu,
                                  icon: const Icon(Icons.home_outlined),
                                  label: const Text('Main Menu'),
                                ),
                              ],
                            ),
                            if (!passed) ...[
                              const SizedBox(height: 28),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 760,
                                ),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.white24),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(20),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Failure reason',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge
                                              ?.copyWith(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        const SizedBox(height: 12),
                                        for (final reason
                                            in _failureReasonSpans())
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 8,
                                            ),
                                            child: Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                const Icon(
                                                  Icons.error_outline,
                                                  color: Colors.white,
                                                  size: 20,
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text.rich(
                                                    reason,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .bodyLarge
                                                        ?.copyWith(
                                                          color: Colors.white,
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LogSaveStatus extends StatelessWidget {
  const _LogSaveStatus({required this.saveLogFuture});

  final Future<SavedTestLog> saveLogFuture;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<SavedTestLog>(
      future: saveLogFuture,
      builder: (context, snapshot) {
        final textStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Colors.white.withValues(alpha: 0.88),
        );

        if (snapshot.connectionState != ConnectionState.done) {
          return Text('Saving log...', style: textStyle);
        }

        if (snapshot.hasError) {
          return Text(
            'Log save failed: ${snapshot.error}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: textStyle,
          );
        }

        final log = snapshot.data!;
        return Text(
          'Log saved: ${log.file.path}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: textStyle,
        );
      },
    );
  }
}
