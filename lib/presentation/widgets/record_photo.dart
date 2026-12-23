import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../providers/fleet_provider.dart';

final photoBytesProvider = FutureProvider.autoDispose
    .family<Uint8List?, String>(
      (Ref ref, String photo) =>
          ref.watch(fleetRepositoryProvider).loadPhoto(photo),
      retry: (_, _) => null,
    );

/// Kayıttaki fotoğraf; cihazdan, bellekten veya sunucudan gelir.
class RecordPhoto extends ConsumerWidget {
  const RecordPhoto(
    this.photo, {
    super.key,
    this.height,
    this.cacheWidth,
    this.fit = BoxFit.cover,
    this.semanticLabel,
    this.missingColor,
  });

  final String photo;
  final double? height;
  final int? cacheWidth;
  final BoxFit fit;
  final String? semanticLabel;
  final Color? missingColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<Uint8List?> bytes = ref.watch(photoBytesProvider(photo));
    if (bytes.isLoading) {
      return SizedBox(
        height: height,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    final Uint8List? data = bytes.value;
    if (data == null) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            tr('Fotoğraf bulunamadı.'),
            style: TextStyle(
              color: missingColor ?? KontakTokens.of(context).subInk,
            ),
          ),
        ),
      );
    }
    return Image.memory(
      data,
      height: height,
      width: height == null ? null : double.infinity,
      cacheWidth: cacheWidth,
      fit: fit,
      semanticLabel: semanticLabel,
    );
  }
}
