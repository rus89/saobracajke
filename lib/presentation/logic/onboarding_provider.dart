// ABOUTME: Persists introduction completion and dismissed screen tips.
// ABOUTME: Resets guidance without touching dashboard filters or dataset preferences.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saobracajke/core/di/repository_providers.dart';

final onboardingProvider =
    NotifierProvider<OnboardingNotifier, OnboardingState>(
      OnboardingNotifier.new,
    );

class OnboardingState {
  const OnboardingState({required this.complete, required this.dismissed});

  final bool complete;
  final List<String> dismissed;
}

class OnboardingNotifier extends Notifier<OnboardingState> {
  static const _completeKey = 'onboarding_complete';
  static const _dismissedKey = 'dismissed_guidance';

  @override
  OnboardingState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return OnboardingState(
      complete: prefs.getBool(_completeKey) ?? false,
      dismissed: prefs.getStringList(_dismissedKey) ?? [],
    );
  }

  Future<void> complete() async {
    final saved = await ref
        .read(sharedPreferencesProvider)
        .setBool(_completeKey, true);
    if (!saved) throw StateError('Guidance could not be saved');
    state = OnboardingState(complete: true, dismissed: state.dismissed);
  }

  Future<void> dismiss(String topic) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final dismissed = {...?prefs.getStringList(_dismissedKey), topic}.toList();
    final saved = await ref
        .read(sharedPreferencesProvider)
        .setStringList(_dismissedKey, dismissed);
    if (!saved) throw StateError('Guidance could not be saved');
    state = OnboardingState(
      complete: state.complete,
      dismissed: prefs.getStringList(_dismissedKey) ?? [],
    );
  }

  Future<void> resetTips() async {
    if (!await ref.read(sharedPreferencesProvider).remove(_dismissedKey)) {
      throw StateError('Guidance could not be reset');
    }
    state = OnboardingState(complete: state.complete, dismissed: const []);
  }
}
