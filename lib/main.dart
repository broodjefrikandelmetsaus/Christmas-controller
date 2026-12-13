import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'hue_client.dart';
import 'native_effect_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ChristmasPremiumApp());
}

class ChristmasPremiumApp extends StatelessWidget {
  const ChristmasPremiumApp({super.key});

  static const Color ink = Color(0xFF090A0A);
  static const Color panel = Color(0xFF141616);
  static const Color line = Color(0xFF292C2C);
  static const Color paper = Color(0xFFF2F2EE);
  static const Color muted = Color(0xFF929693);
  static const Color red = Color(0xFFEF443B);
  static const Color green = Color(0xFF4F9B6A);
  static const Color gold = Color(0xFFD8B45A);

  @override
  Widget build(BuildContext context) {
    final scheme = const ColorScheme.dark(
      primary: red,
      secondary: red,
      surface: panel,
      error: red,
      onPrimary: paper,
      onSecondary: paper,
      onSurface: paper,
      onError: paper,
    );
    return MaterialApp(
      title: 'Christmas Premium',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: scheme,
        scaffoldBackgroundColor: ink,
        fontFamily: 'Roboto',
        textTheme: const TextTheme(
          headlineLarge: TextStyle(
            color: paper,
            fontSize: 36,
            fontWeight: FontWeight.w800,
            height: 0.98,
            letterSpacing: -1.6,
          ),
          headlineMedium: TextStyle(
            color: paper,
            fontSize: 25,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
          ),
          titleLarge: TextStyle(
            color: paper,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
          bodyMedium: TextStyle(color: paper, fontSize: 14, height: 1.4),
          bodySmall: TextStyle(color: muted, fontSize: 12, height: 1.4),
        ),
      ),
      home: const ChristmasHomePage(),
    );
  }
}

class ChristmasHomePage extends StatefulWidget {
  const ChristmasHomePage({super.key});

  @override
  State<ChristmasHomePage> createState() => _ChristmasHomePageState();
}

class _ChristmasHomePageState extends State<ChristmasHomePage>
    with WidgetsBindingObserver {
  static const _storage = FlutterSecureStorage();
  final _ipController = TextEditingController(text: '192.168.178.59');
  final _usernameController = TextEditingController();

  int _tab = 0;
  bool _busy = false;
  bool _stopping = false;
  bool _bridgeReady = false;
  bool _serviceRunning = false;
  bool _mix = false;
  double _speed = 1.0;
  List<String> _missingLights = const [];
  String _statusMessage = 'Verbind met je Hue Bridge om te beginnen.';
  String? _storedHost;
  String? _storedUsername;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSavedSettings();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ipController.dispose();
    _usernameController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshServiceStatus();
    }
  }

  Future<void> _loadSavedSettings() async {
    final host = await _storage.read(key: 'bridge_ip');
    final username = await _storage.read(key: 'hue_username');
    final savedSpeed = double.tryParse(
      await _storage.read(key: 'effect_speed') ?? '',
    );
    final savedMix = await _storage.read(key: 'effect_mix');
    if (!mounted) return;

    _ipController.text = host ?? '192.168.178.59';
    _usernameController.text = username ?? '';
    _storedHost = _ipController.text.trim();
    _storedUsername = username;

    final running = await NativeEffectService.isRunning();
    if (!mounted) return;
    setState(() {
      _serviceRunning = running;
      _speed = (savedSpeed ?? 1.0).clamp(0.5, 2.5).toDouble();
      _mix = savedMix == 'true';
      _statusMessage = running
          ? 'De kerstanimatie draait op de achtergrond.'
          : 'Verbind met je Hue Bridge om te beginnen.';
    });

    if (username != null && username.isNotEmpty && !running) {
      await _verifySavedBridge();
    } else if (username != null && username.isNotEmpty) {
      setState(() {
        _bridgeReady = true;
        _statusMessage = 'Animatie actief — de Bridge is ingesteld.';
      });
    }
  }

  Future<void> _refreshServiceStatus() async {
    final running = await NativeEffectService.isRunning();
    if (!mounted || running == _serviceRunning) return;
    setState(() {
      _serviceRunning = running;
      _stopping = false;
      _statusMessage = running
          ? 'De kerstanimatie draait op de achtergrond.'
          : 'De kerstanimatie is gestopt.';
    });
  }

  Future<void> _verifySavedBridge() async {
    final host = _ipController.text.trim();
    final username = _usernameController.text.trim();
    if (username.isEmpty) return;
    HueClient? client;
    try {
      client = HueClient(host);
      final missing = await client.checkRequiredLights(username);
      if (!mounted) return;
      setState(() {
        _missingLights = missing;
        _bridgeReady = missing.isEmpty;
        _statusMessage = missing.isEmpty
            ? 'Bridge verbonden · alle 8 kerstlampen gevonden.'
            : 'Niet alle 8 vaste kerstlampen gevonden.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _bridgeReady = false;
        _statusMessage = error.toString();
      });
    } finally {
      client?.close();
    }
  }

  Future<void> _connectBridge() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusMessage = 'Verbinding controleren…';
    });
    HueClient? client;
    try {
      final host = _ipController.text.trim();
      final enteredUsername = _usernameController.text.trim();
      client = HueClient(host);

      final username = enteredUsername.isEmpty
          ? await client.pair()
          : enteredUsername;
      final missing = await client.checkRequiredLights(username);

      await _storage.write(key: 'bridge_ip', value: host);
      await _storage.write(key: 'hue_username', value: username);

      if (!mounted) return;
      _usernameController.text = username;
      setState(() {
        _storedHost = host;
        _storedUsername = username;
        _missingLights = missing;
        _bridgeReady = missing.isEmpty;
        _statusMessage = missing.isEmpty
            ? 'Bridge verbonden · alle 8 kerstlampen gevonden.'
            : 'Ontbrekende Hue-lampen: ' + missing.join(', ');
      });
      if (missing.isNotEmpty) {
        _showMessage('Niet alle 8 vaste kerstlampen zijn beschikbaar.');
      } else {
        _showMessage('Hue Bridge verbonden.');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _bridgeReady = false;
        _statusMessage = error.toString();
      });
      _showMessage(error.toString());
    } finally {
      client?.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startAnimation() async {
    if (_busy || _serviceRunning) return;
    if (!_bridgeReady || _storedUsername == null || _storedHost == null) {
      _showMessage('Verbind eerst met je Hue Bridge.');
      setState(() => _tab = 1);
      return;
    }

    setState(() {
      _busy = true;
      _statusMessage = 'Kerstanimatie starten…';
    });
    try {
      await NativeEffectService.start(
        bridgeIp: _storedHost!,
        username: _storedUsername!,
        speed: _speed,
        mix: _mix,
      );
      await Future<void>.delayed(const Duration(milliseconds: 450));
      final running = await NativeEffectService.isRunning();
      if (!mounted) return;
      setState(() {
        _serviceRunning = running;
        _statusMessage = running
            ? 'De kerstanimatie draait. Je kunt de app sluiten.'
            : 'Android heeft de achtergrondservice niet gestart.';
      });
      if (!running) _showMessage('De Hue-animatie kon niet starten.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _statusMessage = 'Starten mislukt: $error');
      _showMessage('Starten mislukt: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stopAnimation({bool showFeedback = true}) async {
    if (_busy || !_serviceRunning) return;
    setState(() {
      _busy = true;
      _stopping = true;
      _statusMessage = 'Lampen herstellen naar warm goud / crème…';
    });
    try {
      await NativeEffectService.stop();
      final deadline = DateTime.now().add(const Duration(seconds: 22));
      var running = true;
      while (DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        running = await NativeEffectService.isRunning();
        if (!running) break;
      }
      if (!mounted) return;
      setState(() {
        _serviceRunning = running;
        _stopping = running;
        _statusMessage = running
            ? 'STOP is verstuurd. De Bridge is nog bezig met herstellen.'
            : 'Gestopt · de 8 kerstlampen zijn teruggezet naar warm goud / crème.';
      });
      if (showFeedback) {
        _showMessage(
          running
              ? 'Herstellen duurt langer dan verwacht. Controleer je Hue Bridge.'
              : 'Animatie gestopt. Alleen de 8 kerstlampen zijn hersteld.',
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _stopping = false;
        _statusMessage = 'Stoppen mislukt: $error';
      });
      if (showFeedback) _showMessage('Stoppen mislukt: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeMix(bool value) async {
    setState(() => _mix = value);
    await _storage.write(key: 'effect_mix', value: value.toString());
    await _updateRunningService();
  }

  Future<void> _changeSpeed(double value) async {
    setState(() => _speed = double.parse(value.toStringAsFixed(1)));
    await _storage.write(key: 'effect_speed', value: _speed.toString());
    await _updateRunningService();
  }

  Future<void> _updateRunningService() async {
    if (!_serviceRunning || _storedUsername == null || _storedHost == null) return;
    try {
      await NativeEffectService.update(
        bridgeIp: _storedHost!,
        username: _storedUsername!,
        speed: _speed,
        mix: _mix,
      );
    } catch (error) {
      _showMessage('Instelling kon niet worden bijgewerkt: $error');
    }
  }

  Future<void> _recallOntspannen() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusMessage = 'Scene Ontspannen voorbereiden…';
    });
    HueClient? client;
    try {
      if (_serviceRunning) {
        await NativeEffectService.stop();
        final deadline = DateTime.now().add(const Duration(seconds: 22));
        while (DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 400));
          if (!await NativeEffectService.isRunning()) break;
        }
      }

      final host = _storedHost ?? _ipController.text.trim();
      final username = _storedUsername ?? _usernameController.text.trim();
      if (username.isEmpty) {
        throw const HueException('Verbind eerst met je Hue Bridge.');
      }
      client = HueClient(host);
      await client.recallOntspannen(username);
      if (!mounted) return;
      setState(() {
        _serviceRunning = false;
        _stopping = false;
        _statusMessage = 'Scene Ontspannen geactiveerd.';
      });
      _showMessage('Scene Ontspannen geactiveerd.');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _serviceRunning = false;
        _stopping = false;
        _statusMessage = error.toString();
      });
      _showMessage(error.toString());
    } finally {
      client?.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF262929),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              children: [
                _topBar(),
                Expanded(
                  child: IndexedStack(
                    index: _tab,
                    children: [
                      _buildControlTab(),
                      _buildBridgeTab(),
                    ],
                  ),
                ),
                _bottomNavigation(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
      child: Row(
        children: [
          const _DotMark(),
          const SizedBox(width: 13),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CHRISTMAS PREMIUM',
                  style: TextStyle(
                    color: ChristmasPremiumApp.paper,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    letterSpacing: 1.35,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'PHILIPS HUE  /  LIGHT CONTROL',
                  style: TextStyle(
                    color: ChristmasPremiumApp.muted,
                    fontSize: 9,
                    letterSpacing: 1.15,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          _StatusPill(
            label: _serviceRunning
                ? 'ACTIVE'
                : _bridgeReady
                    ? 'ONLINE'
                    : 'OFFLINE',
            color: _serviceRunning
                ? ChristmasPremiumApp.red
                : _bridgeReady
                    ? ChristmasPremiumApp.green
                    : ChristmasPremiumApp.muted,
          ),
        ],
      ),
    );
  }

  Widget _buildControlTab() {
    return ListView(
      key: const PageStorageKey('control'),
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
      children: [
        const Text('LIGHTS IN\nMOTION', style: TextStyle(
          color: ChristmasPremiumApp.paper,
          fontSize: 37,
          fontWeight: FontWeight.w800,
          height: 0.98,
          letterSpacing: -1.6,
        )),
        const SizedBox(height: 10),
        const Text(
          'Een rustige, bewegende kerstsfeer. Volledige controle over je Hue-lampen.',
          style: TextStyle(color: ChristmasPremiumApp.muted, fontSize: 13, height: 1.5),
        ),
        const SizedBox(height: 22),
        _animationPanel(),
        const SizedBox(height: 14),
        _speedPanel(),
        const SizedBox(height: 14),
        _mixPanel(),
        const SizedBox(height: 14),
        _scenePanel(),
        const SizedBox(height: 24),
        _sectionHeading('YOUR LIGHTS', '08 / FIXED'),
        const SizedBox(height: 12),
        _lightsPanel(),
        const SizedBox(height: 18),
        _statusMessagePanel(),
      ],
    );
  }

  Widget _animationPanel() {
    final isActive = _serviceRunning;
    return _Panel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _Eyebrow('01  /  EFFECT ENGINE'),
              const Spacer(),
              _StatusPill(
                label: isActive ? 'RUNNING' : 'STANDBY',
                color: isActive ? ChristmasPremiumApp.red : ChristmasPremiumApp.muted,
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  isActive ? 'Christmas\ncycle' : 'Ready when\nyou are.',
                  style: const TextStyle(
                    color: ChristmasPremiumApp.paper,
                    fontSize: 29,
                    fontWeight: FontWeight.w800,
                    height: 1.0,
                    letterSpacing: -0.9,
                  ),
                ),
              ),
              Text(
                isActive ? '●  LIVE' : '○  IDLE',
                style: TextStyle(
                  color: isActive ? ChristmasPremiumApp.red : ChristmasPremiumApp.muted,
                  fontSize: 10,
                  fontFamily: 'monospace',
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _busy
                  ? null
                  : isActive
                      ? _stopAnimation
                      : _startAnimation,
              style: FilledButton.styleFrom(
                backgroundColor: isActive
                    ? ChristmasPremiumApp.red
                    : ChristmasPremiumApp.paper,
                foregroundColor: isActive
                    ? ChristmasPremiumApp.paper
                    : ChristmasPremiumApp.ink,
                disabledBackgroundColor: ChristmasPremiumApp.line,
                disabledForegroundColor: ChristmasPremiumApp.muted,
                padding: const EdgeInsets.symmetric(vertical: 17),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
              ),
              icon: _busy
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(isActive ? Icons.stop_rounded : Icons.play_arrow_rounded),
              label: Text(
                _busy
                    ? (_stopping ? 'RESTORING LIGHTS…' : 'PLEASE WAIT…')
                    : isActive
                        ? 'STOP ANIMATION'
                        : 'START ANIMATION',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          ),
          const SizedBox(height: 11),
          const Text(
            'BACKGROUND SERVICE  /  APP MAY BE CLOSED',
            style: TextStyle(
              color: ChristmasPremiumApp.muted,
              fontSize: 9,
              fontFamily: 'monospace',
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }

  Widget _speedPanel() {
    return _Panel(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _Eyebrow('02  /  PLAY SPEED'),
              const Spacer(),
              Text(
                _speed.toStringAsFixed(1) + 'x',
                style: const TextStyle(
                  color: ChristmasPremiumApp.paper,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: ChristmasPremiumApp.red,
              inactiveTrackColor: ChristmasPremiumApp.line,
              thumbColor: ChristmasPremiumApp.red,
            ),
            child: Slider(
              value: _speed,
              min: 0.5,
              max: 2.5,
              divisions: 20,
              onChanged: (value) => setState(() => _speed = value),
              onChangeEnd: _changeSpeed,
            ),
          ),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('0.5x  /  SLOW', style: _monoSmall),
              Text('2.5x  /  FAST', style: _monoSmall),
            ],
          ),
        ],
      ),
    );
  }

  Widget _mixPanel() {
    return _Panel(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: ChristmasPremiumApp.ink,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: ChristmasPremiumApp.line),
            ),
            child: const Icon(Icons.shuffle_rounded, size: 18, color: ChristmasPremiumApp.paper),
          ),
          const SizedBox(width: 13),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('MIX MODE', style: TextStyle(
                  color: ChristmasPremiumApp.paper,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  letterSpacing: 1,
                )),
                SizedBox(height: 3),
                Text(
                  'Elke lamp krijgt een eigen willekeurige kleur.',
                  style: TextStyle(color: ChristmasPremiumApp.muted, fontSize: 11),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: _mix,
            activeThumbColor: ChristmasPremiumApp.red,
            onChanged: _changeMix,
          ),
        ],
      ),
    );
  }

  Widget _scenePanel() {
    return _Panel(
      padding: const EdgeInsets.all(17),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Eyebrow('03  /  HUE SCENE'),
                SizedBox(height: 7),
                Text(
                  'Ontspannen',
                  style: TextStyle(
                    color: ChristmasPremiumApp.paper,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Terug naar je eigen Hue-scene.',
                  style: TextStyle(color: ChristmasPremiumApp.muted, fontSize: 11),
                ),
              ],
            ),
          ),
          OutlinedButton(
            onPressed: _busy || _storedUsername == null ? null : _recallOntspannen,
            style: OutlinedButton.styleFrom(
              foregroundColor: ChristmasPremiumApp.paper,
              side: const BorderSide(color: ChristmasPremiumApp.line),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text(
              'ACTIVEER',
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _lightsPanel() {
    const lights = <_LightItem>[
      _LightItem('02', 'Hue color lamp 2', 'RED'),
      _LightItem('07', 'Hue color lamp 3', 'GREEN'),
      _LightItem('16', 'Hue color candle 2', 'GOLD'),
      _LightItem('18', 'Hue color candle 3', 'GOLD'),
      _LightItem('21', 'Hue Play Gradient', 'RED'),
      _LightItem('27', 'Hue spot keuken 1', 'GREEN'),
      _LightItem('28', 'Hue spot keuken 2', 'RED'),
      _LightItem('29', 'Hue spot keuken 3', 'GREEN'),
    ];
    return _Panel(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (var index = 0; index < lights.length; index++) ...[
            _LightRow(
              item: lights[index],
              active: _bridgeReady,
            ),
            if (index != lights.length - 1)
              const Divider(height: 1, color: ChristmasPremiumApp.line, indent: 15, endIndent: 15),
          ],
        ],
      ),
    );
  }

  Widget _statusMessagePanel() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline_rounded, color: ChristmasPremiumApp.muted, size: 16),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            _statusMessage,
            style: const TextStyle(color: ChristmasPremiumApp.muted, fontSize: 11, height: 1.45),
          ),
        ),
      ],
    );
  }

  Widget _buildBridgeTab() {
    return ListView(
      key: const PageStorageKey('bridge'),
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
      children: [
        const Text('BRIDGE\nSETUP', style: TextStyle(
          color: ChristmasPremiumApp.paper,
          fontSize: 37,
          fontWeight: FontWeight.w800,
          height: 0.98,
          letterSpacing: -1.6,
        )),
        const SizedBox(height: 10),
        const Text(
          'Maak verbinding met je Hue Bridge op hetzelfde lokale netwerk.',
          style: TextStyle(color: ChristmasPremiumApp.muted, fontSize: 13, height: 1.5),
        ),
        const SizedBox(height: 22),
        _Panel(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Eyebrow('01  /  LOCAL CONNECTION'),
              const SizedBox(height: 18),
              const _FieldLabel('HUE BRIDGE IPv4'),
              const SizedBox(height: 7),
              _textField(
                controller: _ipController,
                hint: '192.168.178.59',
                keyboardType: TextInputType.text,
              ),
              const SizedBox(height: 16),
              const _FieldLabel('HUE API USERNAME'),
              const SizedBox(height: 7),
              _textField(
                controller: _usernameController,
                hint: 'Leeg laten om opnieuw te koppelen',
                obscureText: true,
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _connectBridge,
                  style: FilledButton.styleFrom(
                    backgroundColor: ChristmasPremiumApp.paper,
                    foregroundColor: ChristmasPremiumApp.ink,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                  ),
                  icon: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.link_rounded, size: 18),
                  label: Text(
                    _busy
                        ? 'CONNECTING…'
                        : _usernameController.text.trim().isEmpty
                            ? 'PAIR HUE BRIDGE'
                            : 'SAVE & TEST CONNECTION',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1),
                  ),
                ),
              ),
              const SizedBox(height: 13),
              const Text(
                'Voor opnieuw koppelen: laat de gebruikersnaam leeg, druk op de linkknop van de Hue Bridge en tik daarna op PAIR HUE BRIDGE.',
                style: TextStyle(color: ChristmasPremiumApp.muted, fontSize: 11, height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _Panel(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Eyebrow('02  /  DEVICE CHECK'),
              const SizedBox(height: 12),
              _checkRow('Hue Bridge', _bridgeReady),
              const Divider(height: 20, color: ChristmasPremiumApp.line),
              _checkRow('8 vaste kerstlampen', _bridgeReady),
              if (_missingLights.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  'Niet gevonden: ' + _missingLights.join(', '),
                  style: const TextStyle(color: ChristmasPremiumApp.red, fontSize: 11),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                _statusMessage,
                style: const TextStyle(color: ChristmasPremiumApp.muted, fontSize: 11, height: 1.45),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const _Panel(
          padding: EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Eyebrow('03  /  PRIVACY & SCOPE'),
              SizedBox(height: 10),
              Text(
                'Christmas Premium stuurt alleen opdrachten naar Hue-lampen 2, 7, 16, 18, 21, 27, 28 en 29. Slimme stekkers en andere lampen worden niet door de kerstanimatie of STOP aangepast.',
                style: TextStyle(color: ChristmasPremiumApp.muted, fontSize: 12, height: 1.55),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String hint,
    TextInputType? keyboardType,
    bool obscureText = false,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      autocorrect: false,
      enableSuggestions: false,
      style: const TextStyle(
        color: ChristmasPremiumApp.paper,
        fontSize: 14,
        fontFamily: 'monospace',
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: ChristmasPremiumApp.muted, fontSize: 12),
        filled: true,
        fillColor: ChristmasPremiumApp.ink,
        contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 15),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: ChristmasPremiumApp.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: ChristmasPremiumApp.red, width: 1.2),
        ),
      ),
    );
  }

  Widget _checkRow(String label, bool checked) {
    return Row(
      children: [
        Icon(
          checked ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
          color: checked ? ChristmasPremiumApp.green : ChristmasPremiumApp.muted,
          size: 17,
        ),
        const SizedBox(width: 9),
        Expanded(child: Text(label, style: const TextStyle(color: ChristmasPremiumApp.paper, fontSize: 12))),
        Text(
          checked ? 'READY' : 'NOT CHECKED',
          style: TextStyle(
            color: checked ? ChristmasPremiumApp.green : ChristmasPremiumApp.muted,
            fontSize: 9,
            fontFamily: 'monospace',
            letterSpacing: 0.8,
          ),
        ),
      ],
    );
  }

  Widget _sectionHeading(String title, String meta) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            color: ChristmasPremiumApp.paper,
            fontWeight: FontWeight.w800,
            fontSize: 12,
            letterSpacing: 1.4,
          ),
        ),
        const Spacer(),
        Text(meta, style: _monoSmall),
      ],
    );
  }

  Widget _bottomNavigation() {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
      decoration: const BoxDecoration(
        color: ChristmasPremiumApp.ink,
        border: Border(top: BorderSide(color: ChristmasPremiumApp.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _NavItem(
              icon: Icons.tune_rounded,
              label: 'CONTROL',
              selected: _tab == 0,
              onTap: () => setState(() => _tab = 0),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _NavItem(
              icon: Icons.hub_outlined,
              label: 'BRIDGE',
              selected: _tab == 1,
              onTap: () => setState(() => _tab = 1),
            ),
          ),
        ],
      ),
    );
  }
}

const _monoSmall = TextStyle(
  color: ChristmasPremiumApp.muted,
  fontSize: 9,
  fontFamily: 'monospace',
  letterSpacing: 0.65,
);

class _DotMark extends StatelessWidget {
  const _DotMark();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 28,
      height: 28,
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: List.generate(9, (index) {
          final isRed = index == 2 || index == 6;
          return Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: isRed ? ChristmasPremiumApp.red : ChristmasPremiumApp.paper,
              shape: BoxShape.circle,
            ),
          );
        }),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.padding = const EdgeInsets.all(16)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: ChristmasPremiumApp.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ChristmasPremiumApp.line, width: 0.8),
      ),
      child: child,
    );
  }
}

class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: ChristmasPremiumApp.muted,
        fontSize: 9,
        fontFamily: 'monospace',
        fontWeight: FontWeight.w700,
        letterSpacing: 1.0,
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: ChristmasPremiumApp.paper,
        fontSize: 10,
        fontWeight: FontWeight.w800,
        letterSpacing: 1,
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withAlpha(25),
        border: Border.all(color: color.withAlpha(100)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 8,
              fontWeight: FontWeight.w800,
              fontFamily: 'monospace',
              letterSpacing: 0.85,
            ),
          ),
        ],
      ),
    );
  }
}

class _LightItem {
  const _LightItem(this.id, this.name, this.colorLabel);
  final String id;
  final String name;
  final String colorLabel;
}

class _LightRow extends StatelessWidget {
  const _LightRow({required this.item, required this.active});
  final _LightItem item;
  final bool active;

  Color get _color {
    switch (item.colorLabel) {
      case 'RED':
        return ChristmasPremiumApp.red;
      case 'GREEN':
        return ChristmasPremiumApp.green;
      default:
        return ChristmasPremiumApp.gold;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Container(
            width: 25,
            height: 25,
            decoration: BoxDecoration(
              color: _color.withAlpha(25),
              border: Border.all(color: _color.withAlpha(90)),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Center(
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: _color, shape: BoxShape.circle),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(
                    color: ChristmasPremiumApp.paper,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'ID ' + item.id,
                  style: const TextStyle(
                    color: ChristmasPremiumApp.muted,
                    fontSize: 9,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          Text(
            item.colorLabel,
            style: TextStyle(
              color: active ? _color : ChristmasPremiumApp.muted,
              fontSize: 8,
              fontWeight: FontWeight.w800,
              fontFamily: 'monospace',
              letterSpacing: 0.7,
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? ChristmasPremiumApp.panel : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? ChristmasPremiumApp.line : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? ChristmasPremiumApp.red : ChristmasPremiumApp.muted,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: selected ? ChristmasPremiumApp.paper : ChristmasPremiumApp.muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
