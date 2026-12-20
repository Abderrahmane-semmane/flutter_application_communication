import 'package:flutter/material.dart';

import '../services/crypto_demo.dart';

class CryptoDemoScreen extends StatefulWidget {
  const CryptoDemoScreen({super.key});

  @override
  State<CryptoDemoScreen> createState() => _CryptoDemoScreenState();
}

class _CryptoDemoScreenState extends State<CryptoDemoScreen> {
  final _text = TextEditingController(text: 'Salut Bob, ceci est une démo !');
  CryptoDemoReport? _report;
  bool _running = false;
  bool _failed = false;

  Future<void> _run() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _running = true;
      _failed = false;
      _report = null;
    });
    try {
      final report = await runCryptoDemo(text);
      if (mounted) setState(() => _report = report);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Démonstration du chiffrement')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Confidentialité et intégrité',
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Alice et Bob sont simulés sur cet appareil avec des clés '
                'temporaires. Ce test fonctionne sans compte ni serveur.',
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _text,
                enabled: !_running,
                maxLength: 120,
                decoration: const InputDecoration(
                  labelText: 'Message en clair',
                ),
                onChanged: (_) => setState(() {
                  _report = null;
                  _failed = false;
                }),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: _running || _text.text.trim().isEmpty
                      ? null
                      : _run,
                  icon: const Icon(Icons.lock_outline),
                  label: const Text('Tester le chiffrement'),
                ),
              ),
              if (_running) ...[
                const SizedBox(height: 16),
                const LinearProgressIndicator(
                  semanticsLabel: 'Génération des clés et vérification',
                ),
              ],
              if (_failed)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    'Impossible de terminer la démonstration. Réessaie.',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              if (_report case final report?) ...[
                const SizedBox(height: 24),
                Text('Résultats', style: theme.textTheme.titleLarge),
                for (final check in report.checks)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      check.passed
                          ? Icons.check_circle_outline
                          : Icons.error_outline,
                      color: check.passed
                          ? theme.colorScheme.primary
                          : theme.colorScheme.error,
                    ),
                    title: Text(check.title),
                    subtitle: Text(
                      '${check.passed ? check.expected : 'Échec du test'}\n${check.detail}',
                    ),
                  ),
                const SizedBox(height: 20),
                Text(
                  'Paquet de démonstration',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                const Text(
                  'data contient le message protégé par AES-256-GCM. '
                  'encrypted_session_key contient la clé AES protégée par '
                  'RSA-OAEP-SHA256. Les deux champs sont affichés en Base64.',
                ),
                const SizedBox(height: 10),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(
                      report.packet,
                      style: const TextStyle(fontFamily: 'monospace'),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
