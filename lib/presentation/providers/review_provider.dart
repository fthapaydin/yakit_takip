import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_review/in_app_review.dart';

import '../../data/datasources/local/secure_session_vault.dart';
import '../../data/services/demo_account.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/services/review_prompt.dart';
import 'auth_provider.dart';
import 'fleet_provider.dart';

const String kReviewAskedKey = 'review_asked_at';

/// Mağazanın puan penceresini açar; testte değiştirilir.
final Provider<Future<void> Function()> reviewRequesterProvider =
    Provider<Future<void> Function()>(
      (Ref ref) => () async {
        final InAppReview review = InAppReview.instance;
        if (await review.isAvailable()) await review.requestReview();
      },
    );

/// Yeni dolum kaydedildikten sonra çağrılır.
Future<void> maybeAskForReview(WidgetRef ref) async {
  final AppUser? user = ref.read(authControllerProvider).user;
  if (user == null || user.email == DemoAccount.email) return;
  try {
    final SessionVault vault = ref.read(sessionVaultProvider);
    final int fills = ref.read(fleetControllerProvider).entries.length;
    final Future<void> Function() request = ref.read(reviewRequesterProvider);
    final DateTime now = DateTime.now();
    if (!ReviewPrompt.due(
      fills: fills,
      startedAt: user.createdAt,
      askedBefore: await vault.read(kReviewAskedKey) != null,
      now: now,
    )) {
      return;
    }
    await vault.write(kReviewAskedKey, now.toIso8601String());
    await request();
  } catch (_) {
    // Puan penceresi açılamazsa kayıt akışı etkilenmez
  }
}
