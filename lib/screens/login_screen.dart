import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_name.dart';
import '../app_theme.dart';
import '../services/auth_service.dart';
import '../services/crypto_service.dart';
import 'home_screen.dart';
import 'crypto_demo_screen.dart';

String _defaultServer() {
  if (kIsWeb) {
    final address = Uri.base.host;
    if (address == 'localhost') return '127.0.0.1';
    if (Uri.base.scheme != 'https') {
      return address.contains(':') ? '[$address]' : address;
    }
    return Uri(
      scheme: 'wss',
      host: address,
      port: AuthService.defaultPort,
      path: '/ws',
    ).toString();
  }
  if (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS) {
    return '';
  }
  return '127.0.0.1';
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.serverUrl});

  final String? serverUrl;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final _server = TextEditingController(
    text: widget.serverUrl ?? _defaultServer(),
  );
  final _user = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _showPassword = false;
  bool _loading = false;
  String? _error;

  Future<void> _submit() async {
    if (_loading) return;
    final name = _user.text.trim();
    final password = _password.text;
    final server = AuthService.serverUri(_server.text);
    if (server == null || name.isEmpty || password.isEmpty) {
      setState(
        () => _error = server == null
            ? 'Saisis l’adresse du PC sur le réseau, par exemple 192.168.137.1.'
            : 'Saisis ton nom d’utilisateur et ton mot de passe.',
      );
      return;
    }
    if (_register && name.runes.length < 3) {
      setState(() => _error = 'Choisis un nom d’au moins 3 caractères.');
      return;
    }
    if (_register && password.runes.length < 8) {
      setState(
        () => _error = 'Choisis un mot de passe d’au moins 8 caractères.',
      );
      return;
    }

    CryptoService.warmUpWebKey();
    setState(() {
      _loading = true;
      _error = null;
    });
    final auth = AuthService(wsUrl: server.toString());
    String? error;
    if (_register) error = await auth.register(name, password);
    if (!mounted) return;
    if (error == null && !auth.isLoggedIn) {
      error = await auth.login(name, password);
    }
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _error = error;
        _loading = false;
      });
      return;
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => HomeScreen(auth: auth)),
    );
  }

  @override
  void dispose() {
    _server.dispose();
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 850;
            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(wide ? 36 : 18),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      border: Border.all(color: AppColors.border),
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: wide
                          ? IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Expanded(child: _BrandPanel()),
                                  Expanded(child: _form(wide: true)),
                                ],
                              ),
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const _BrandPanel(compact: true),
                                _form(wide: false),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _form({required bool wide}) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.all(wide ? 36 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Connexion')),
              ButtonSegment(value: true, label: Text('Inscription')),
            ],
            selected: {_register},
            showSelectedIcon: false,
            onSelectionChanged: _loading
                ? null
                : (selection) => setState(() {
                    _register = selection.first;
                    _error = null;
                  }),
          ),
          const SizedBox(height: 23),
          Text(
            _register ? 'Créer un compte' : 'Se connecter',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 17),
          TextField(
            controller: _user,
            enabled: !_loading,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Nom d’utilisateur',
              prefixIcon: Icon(Icons.person_outline),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            enabled: !_loading,
            obscureText: !_showPassword,
            onTap: CryptoService.warmUpWebKey,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Mot de passe',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                tooltip: _showPassword
                    ? 'Masquer le mot de passe'
                    : 'Afficher le mot de passe',
                onPressed: () => setState(() => _showPassword = !_showPassword),
                icon: Icon(
                  _showPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _server,
            enabled: !_loading,
            autocorrect: false,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Adresse du serveur',
              hintText: '192.168.137.1',
              prefixIcon: Icon(Icons.router_outlined),
            ),
          ),
          if (_error case final error?) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _loading ? null : _submit,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            icon: _loading
                ? const SizedBox.square(
                    dimension: 17,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    _register
                        ? Icons.person_add_alt_1_outlined
                        : Icons.arrow_forward,
                  ),
            label: Text(
              _loading
                  ? (_register
                        ? 'Création du compte…'
                        : 'Vérification des identifiants…')
                  : (_register ? 'Créer le compte' : 'Se connecter'),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Sur le PC, utilise 127.0.0.1. Sur le téléphone, utilise l’adresse du PC sur son Wi-Fi.',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _loading
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CryptoDemoScreen(),
                    ),
                  ),
            icon: const Icon(Icons.shield_outlined),
            label: const Text('Démonstration du chiffrement'),
          ),
        ],
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.sidebar, Color(0xFF0D5C50)],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(compact ? 22 : 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.mint,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: EdgeInsets.all(compact ? 10 : 15),
                child: Icon(
                  Icons.forum_rounded,
                  color: AppColors.primary,
                  size: compact ? 23 : 33,
                ),
              ),
            ),
            SizedBox(height: compact ? 12 : 26),
            Text(
              appName,
              style: TextStyle(
                fontSize: compact ? 22 : 32,
                fontWeight: FontWeight.w800,
                letterSpacing: -.7,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'Messagerie locale',
              style: TextStyle(color: AppColors.sidebarMuted, fontSize: 15),
            ),
            if (!compact) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 30),
                child: Divider(color: AppColors.sidebarSelected, height: 1),
              ),
              const Row(
                children: [
                  Icon(Icons.wifi, color: AppColors.mint),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Échange des messages et des photos sur le même réseau Wi-Fi.',
                      style: TextStyle(
                        color: AppColors.sidebarMuted,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
