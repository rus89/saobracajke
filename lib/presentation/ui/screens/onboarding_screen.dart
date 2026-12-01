// ABOUTME: Introduces accident statistics, map exploration, and dataset limitations.
// ABOUTME: Offers persistent skip and finish choices after database bootstrap succeeds.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saobracajke/presentation/logic/onboarding_provider.dart';

class OnboardingGate extends ConsumerWidget {
  const OnboardingGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(onboardingProvider).complete
        ? child
        : const OnboardingScreen();
  }
}

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.onComplete});

  final VoidCallback? onComplete;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;
  bool _saving = false;
  String? _error;

  static const _cards = [
    (
      Icons.directions_car_outlined,
      'Dobrodošli u Saobracajke',
      'Istražite podatke o saobraćajnim nezgodama u Srbiji. Pregled i lista rade i bez interneta.',
    ),
    (
      Icons.dashboard_outlined,
      'Pregled i poređenje',
      'Izaberite godinu i policijsku upravu za statistiku. Procenti porede isti period prethodne godine kada su podaci dostupni. Delimična godina je posebno označena.',
    ),
    (
      Icons.map_outlined,
      'Mapa i lista nezgoda',
      'Brojevi na mapi predstavljaju grupe nezgoda. Približite mapu za pojedinačne lokacije i dodirnite oznaku za detalje. Lista prikazuje i nezgode bez koordinata. Podloga mape zahteva internet.',
    ),
    (
      Icons.info_outline,
      'Razumevanje podataka',
      'Izvor je MUP preko data.gov.rs. Podaci su istorijski i mogu biti nepotpuni. Ovo nije prikaz saobraćaja uživo niti procena bezbednosti rute. Savete i uvod možete ponovo uključiti u O aplikaciji.',
    ),
  ];

  Future<void> _complete() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(onboardingProvider.notifier).complete();
      if (mounted) widget.onComplete?.call();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Uvod nije sačuvan. Pokušajte ponovo.';
        });
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Kratak vodič')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _cards.length,
                onPageChanged: (page) => setState(() => _page = page),
                itemBuilder: (context, index) {
                  final (icon, title, body) = _cards[index];
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              icon,
                              size: 72,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(height: 24),
                            Text(
                              title,
                              style: theme.textTheme.headlineMedium,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              body,
                              style: theme.textTheme.bodyLarge,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (_error != null)
              Padding(padding: const EdgeInsets.all(8), child: Text(_error!)),
            Text('Korak ${_page + 1} od ${_cards.length}'),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: _saving ? null : _complete,
                    child: const Text('Preskoči'),
                  ),
                  if (_page > 0)
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () => _controller.previousPage(
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeInOut,
                            ),
                      child: const Text('Nazad'),
                    ),
                  FilledButton(
                    onPressed: _saving
                        ? null
                        : _page == _cards.length - 1
                        ? _complete
                        : () => _controller.nextPage(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeInOut,
                          ),
                    child: Text(_page == _cards.length - 1 ? 'Počni' : 'Dalje'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
