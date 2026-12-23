import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/local/secure_session_vault.dart';
import 'auth_provider.dart';

/// Bu hesabın son yedek tarihi. Kayıtlar yalnızca telefondaysa telefonla
/// birlikte kaybolur; Garaj sayfası yedeğin ne zaman alındığını gösterir.
class LastBackupNotifier extends AsyncNotifier<DateTime?> {
  static String keyOf(String userId) => 'last_backup_$userId';

  @override
  Future<DateTime?> build() async {
    final SessionVault vault = ref.watch(sessionVaultProvider);
    final String? user = ref.watch(
      authControllerProvider.select((AuthState s) => s.user?.id),
    );
    if (user == null) return null;
    return DateTime.tryParse(await vault.read(keyOf(user)) ?? '');
  }

  Future<void> mark(DateTime at) async {
    final String? user = ref.read(authControllerProvider).user?.id;
    if (user == null) return;
    await ref.read(sessionVaultProvider).write(keyOf(user), '$at');
    state = AsyncData<DateTime?>(at);
  }
}

final AsyncNotifierProvider<LastBackupNotifier, DateTime?> lastBackupProvider =
    AsyncNotifierProvider<LastBackupNotifier, DateTime?>(
      LastBackupNotifier.new,
    );
