import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'server.dart';

const _background = Color(0xFF101214);
const _surface = Color(0xFF191C1F);
const _outline = Color(0xFF2C3034);
const _amber = Color(0xFFFFAE60);
const _muted = Color(0xFFAAB1B7);
const _green = Color(0xFF84D9A2);
const _smrpGame = MethodChannel('athloncity/smrp_game');
final _validNickname = RegExp(r'^[A-Za-z0-9_.$@=()\[\]]{3,24}$');

void main() => runApp(const LauncherApp());

class LauncherApp extends StatelessWidget {
  const LauncherApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colors =
        ColorScheme.fromSeed(
          seedColor: _amber,
          brightness: Brightness.dark,
        ).copyWith(
          primary: _amber,
          onPrimary: const Color(0xFF261508),
          surface: _surface,
          outlineVariant: _outline,
        );
    return MaterialApp(
      title: 'Athlon City Launcher',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: colors,
        scaffoldBackgroundColor: _background,
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
          filled: true,
          fillColor: _background,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            textStyle: const TextStyle(
              fontFamily: 'Roboto',
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
      home: const LauncherHome(),
    );
  }
}

class LauncherHome extends StatefulWidget {
  const LauncherHome({super.key});

  @override
  State<LauncherHome> createState() => _LauncherHomeState();
}

class _LauncherHomeState extends State<LauncherHome> {
  var _settings = const ServerSettings(host: '', port: 7777, clientScheme: '');
  ServerInfo? _info;
  bool _checking = false;
  bool _joining = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final settings = await ServerSettings.load();
      if (!mounted || _request != 0) return;
      setState(() => _settings = settings);
      await _refresh();
    } on PlatformException {
      if (mounted) _notice('Could not read saved server settings.');
    }
  }

  Future<void> _refresh() async {
    final request = ++_request;
    if (!_settings.isConfigured) return;

    setState(() => _checking = true);
    final info = await ServerInfo.query(_settings);
    if (!mounted || request != _request) return;
    setState(() {
      _info = info;
      _checking = false;
    });
  }

  Future<void> _edit() async {
    final result = await showModalBottomSheet<ServerSettings>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _ServerSettingsSheet(settings: _settings),
    );
    if (result == null || !mounted) return;
    ++_request;
    setState(() {
      _settings = result;
      _info = null;
    });
    await _refresh();
  }

  void _notice(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _settings.address));
    if (mounted) _notice('Server address copied.');
  }

  Future<void> _join() async {
    if (_joining) return;
    setState(() => _joining = true);
    try {
      final status = await _smrpGame.invokeMethod<String>('status');
      if (!mounted) return;
      switch (status) {
        case 'runtimeRequired':
          _notice('This build needs the SMRP game runtime.');
        case 'cacheRequired':
          final imported = await _importGameFiles();
          if (imported && mounted) await _playEmbedded();
        case 'ready':
          await _playEmbedded();
        default:
          await _joinExternal();
      }
    } on MissingPluginException {
      if (mounted) await _joinExternal();
    } on PlatformException catch (error) {
      if (mounted) _notice(error.message ?? 'Could not open the game.');
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  Future<bool> _importGameFiles() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Import SMRP game files'),
        content: const Text('Select your SMRP game-cache ZIP from this phone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Select ZIP'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return false;
    _notice('Keep Athlon City open while the game files import.');
    final imported = await _smrpGame.invokeMethod<bool>('importCache') ?? false;
    if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
    return imported;
  }

  Future<void> _playEmbedded() async {
    final prefs = SharedPreferencesAsync();
    var nickname = await prefs.getString('player_nickname') ?? '';
    if (!mounted) return;
    final form = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        void play() {
          if (form.currentState?.validate() == true) {
            Navigator.of(context).pop(true);
          }
        }

        return AlertDialog(
          title: const Text('Enter your nickname'),
          content: Form(
            key: form,
            child: TextFormField(
              initialValue: nickname,
              autocorrect: false,
              textInputAction: TextInputAction.go,
              decoration: const InputDecoration(labelText: 'Nickname'),
              onChanged: (value) => nickname = value.trim(),
              validator: (value) => _validNickname.hasMatch(value?.trim() ?? '')
                  ? null
                  : 'Use 3–24 SA-MP nickname characters.',
              onFieldSubmitted: (_) => play(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: play, child: const Text('Play')),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;

    await prefs.setString('player_nickname', nickname);
    await _smrpGame.invokeMethod<void>('play', {
      'host': _settings.host,
      'port': _settings.port,
      'nickname': nickname,
    });
  }

  Future<void> _joinExternal() async {
    final uri = _settings.joinUri;
    if (uri != null) {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
      } on PlatformException {
        // Show manual connection instructions when Android cannot open the app.
      }
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Connect in your client'),
        content: Text(
          'Open your Android multiplayer client, then add this server:\n\n'
          '${_settings.address}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              unawaited(_copy());
            },
            child: const Text('Copy address'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _background,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 20,
        title: const Row(
          children: [
            Icon(Icons.bolt_rounded, color: _amber, size: 27),
            SizedBox(width: 8),
            Text(
              'ATHLON CITY',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                letterSpacing: 2.5,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Server settings',
            onPressed: _edit,
            icon: const Icon(Icons.tune_rounded),
          ),
          const SizedBox(width: 10),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              const _Hero(),
              const SizedBox(height: 18),
              _ServerPanel(
                settings: _settings,
                info: _info,
                checking: _checking,
                onRefresh: _refresh,
                onEdit: _edit,
                onCopy: _copy,
                joining: _joining,
                onJoin: _join,
              ),
              const SizedBox(height: 24),
              const Text(
                'IN-GAME COMMANDS',
                style: TextStyle(
                  color: _muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.8,
                ),
              ),
              const SizedBox(height: 11),
              const _Panel(
                child: Column(
                  children: [
                    _CommandRow(
                      icon: Icons.directions_car_filled_outlined,
                      title: 'Garage',
                      command: '/garage',
                      description: 'Choose a ride or find your current car.',
                    ),
                    Divider(color: _outline, height: 1),
                    _CommandRow(
                      icon: Icons.smartphone_rounded,
                      title: 'City phone',
                      command: '/phone',
                      description: 'Send a message or set a waypoint.',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              'assets/athlon-night.webp',
              fit: BoxFit.cover,
              alignment: const Alignment(0.15, 0),
              excludeFromSemantics: true,
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x10202532), Color(0xED08090C)],
                  stops: [0.28, 1],
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 246),
            child: const Align(
              alignment: Alignment.bottomLeft,
              heightFactor: 1,
              child: Padding(
                padding: EdgeInsets.fromLTRB(19, 134, 19, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'SAN ANDREAS MULTIPLAYER',
                      style: TextStyle(
                        color: _amber,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.7,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Join the city',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        height: 1.04,
                        letterSpacing: -1.3,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: _surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _outline),
    ),
    child: child,
  );
}

class _ServerPanel extends StatelessWidget {
  const _ServerPanel({
    required this.settings,
    required this.info,
    required this.checking,
    required this.onRefresh,
    required this.onEdit,
    required this.onCopy,
    required this.joining,
    required this.onJoin,
  });

  final ServerSettings settings;
  final ServerInfo? info;
  final bool checking;
  final VoidCallback onRefresh;
  final VoidCallback onEdit;
  final VoidCallback onCopy;
  final bool joining;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final online = !checking && info != null;
    final status = switch ((settings.isConfigured, checking, online)) {
      (false, _, _) => 'Setup needed',
      (_, true, _) => 'Checking',
      (_, _, true) => 'Online',
      _ => 'No response',
    };
    return _Panel(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.dns_outlined, color: _amber, size: 19),
                const SizedBox(width: 9),
                const Expanded(
                  child: Text(
                    'Game server',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Flexible(
                  child: Text(
                    online ? '● $status' : status,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      color: online ? _green : _muted,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
                if (settings.isConfigured)
                  IconButton(
                    tooltip: 'Refresh server status',
                    onPressed: checking ? null : onRefresh,
                    icon: const Icon(Icons.refresh, size: 20),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (settings.isConfigured) ...[
              if (info?.name case final name? when name.isNotEmpty)
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              Text(settings.address, style: const TextStyle(color: _muted)),
              if (online)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${info!.players}/${info!.capacity} players'
                    '${info!.passwordRequired ? ' · Password required' : ''}',
                    style: const TextStyle(color: _muted),
                  ),
                ),
            ] else
              const Text(
                'Add your server address to check who’s online and join.',
                style: TextStyle(color: _muted),
              ),
            const SizedBox(height: 14),
            if (settings.isConfigured)
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: joining ? null : onJoin,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(joining ? 'Please wait…' : 'Join server'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton.outlined(
                    tooltip: 'Copy server address',
                    onPressed: onCopy,
                    icon: const Icon(Icons.content_copy_rounded, size: 20),
                    constraints: const BoxConstraints.tightFor(
                      width: 52,
                      height: 52,
                    ),
                  ),
                ],
              )
            else
              FilledButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Set up server'),
              ),
          ],
        ),
      ),
    );
  }
}

class _CommandRow extends StatelessWidget {
  const _CommandRow({
    required this.icon,
    required this.title,
    required this.command,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String command;
  final String description;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 4),
    leading: Icon(icon, color: _amber, size: 24),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(description, style: const TextStyle(color: _muted)),
        Text(
          command,
          style: const TextStyle(
            color: _amber,
            fontFamily: 'monospace',
            fontSize: 12,
          ),
        ),
      ],
    ),
  );
}

class _ServerSettingsSheet extends StatefulWidget {
  const _ServerSettingsSheet({required this.settings});

  final ServerSettings settings;

  @override
  State<_ServerSettingsSheet> createState() => _ServerSettingsSheetState();
}

class _ServerSettingsSheetState extends State<_ServerSettingsSheet> {
  final _form = GlobalKey<FormState>();
  late final _host = TextEditingController(text: widget.settings.host);
  late final _port = TextEditingController(text: '${widget.settings.port}');
  late final _scheme = TextEditingController(
    text: widget.settings.clientScheme,
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _scheme.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final settings = ServerSettings(
      host: _host.text.trim().toLowerCase(),
      port: int.parse(_port.text.trim()),
      clientScheme: _scheme.text.trim().toLowerCase(),
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await settings.save();
      if (mounted) Navigator.of(context).pop(settings);
    } on PlatformException {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save settings. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Server settings',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _host,
                  autocorrect: false,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Hostname or IPv4 address',
                    hintText: 'rp.example.com',
                  ),
                  validator: (value) =>
                      ServerSettings.validHost(value!.trim().toLowerCase())
                      ? null
                      : 'Enter a hostname or IPv4 address.',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _port,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(5),
                  ],
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'UDP port'),
                  validator: (value) {
                    final port = int.tryParse(value!.trim());
                    return port != null && port >= 1 && port <= 65535
                        ? null
                        : 'Enter a port between 1 and 65535.';
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _scheme,
                  autocorrect: false,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Client link scheme (optional)',
                    helperText:
                        'Use the scheme documented by your multiplayer client.',
                    helperMaxLines: 2,
                  ),
                  validator: (value) =>
                      ServerSettings.validScheme(value!.trim().toLowerCase())
                      ? null
                      : 'Enter the client’s custom scheme, without ://.',
                  onFieldSubmitted: (_) => _save(),
                ),
                if (_error case final error?) ...[
                  const SizedBox(height: 8),
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving…' : 'Save server'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
