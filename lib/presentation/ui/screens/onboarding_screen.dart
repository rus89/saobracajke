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
      'Dobrodošli',
      'Istražite saobraćajne nezgode u Srbiji.',
    ),
    (
      Icons.dashboard_outlined,
      'Pregled i poređenje',
      'Izaberite godinu i policijsku upravu za statistiku. Procenti porede isti period prethodne godine kada su podaci dostupni. Delimična godina je posebno označena. Pregled radi i bez interneta.',
    ),
    (
      Icons.map_outlined,
      'Mapa i lista nezgoda',
      'Brojevi na mapi predstavljaju grupe nezgoda. Približite mapu za pojedinačne lokacije i dodirnite oznaku za detalje. Lista radi i bez interneta i prikazuje nezgode bez koordinata. Podloga mape zahteva internet.',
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
    final appTheme = Theme.of(context);
    final theme = ThemeData(
      useMaterial3: true,
      colorScheme: appTheme.colorScheme,
      scaffoldBackgroundColor: appTheme.scaffoldBackgroundColor,
    );
    final isLast = _page == _cards.length - 1;
    return Theme(
      data: theme,
      child: Scaffold(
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
                    return LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 32,
                              vertical: 24,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  icon,
                                  size: 80,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(height: 32),
                                Text(
                                  title,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  body,
                                  style: Theme.of(context).textTheme.bodyLarge,
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (_error != null)
                Padding(padding: const EdgeInsets.all(8), child: Text(_error!)),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final skip = TextButton(
                      onPressed: _saving ? null : _complete,
                      child: const Text('Preskoči'),
                    );
                    final next = FilledButton(
                      onPressed: _saving
                          ? null
                          : isLast
                          ? _complete
                          : () => _controller.nextPage(
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeInOut,
                            ),
                      child: Text(isLast ? 'Počni' : 'Dalje'),
                    );
                    final indicator = _PageIndicator(
                      count: _cards.length,
                      current: _page,
                    );
                    if (constraints.maxWidth <
                        260 * MediaQuery.textScalerOf(context).scale(1)) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          indicator,
                          const SizedBox(height: 8),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 12,
                            runSpacing: 8,
                            children: [skip, next],
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        skip,
                        const Spacer(),
                        indicator,
                        const Spacer(),
                        next,
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageIndicator extends StatelessWidget {
  const _PageIndicator({required this.count, required this.current});

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Korak ${current + 1} od $count',
      liveRegion: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(count, (index) {
          final active = index == current;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: active ? 16 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: active ? colors.primary : colors.onSurfaceVariant,
              borderRadius: BorderRadius.circular(4),
            ),
          );
        }),
      ),
    );
  }
}
