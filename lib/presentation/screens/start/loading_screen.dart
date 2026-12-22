import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../widgets/kontak_widgets.dart';

/// Açılış: anahtar "kapalı"dan "kontak"a döner. Veri hâlâ gelmediyse altında
/// ince bir çubuk belirir.
class LoadingScreen extends StatefulWidget {
  const LoadingScreen({super.key, required this.onIntroDone});

  /// Anahtar dönüşü bitince bir kez çağrılır.
  final VoidCallback onIntroDone;

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );
  late final Animation<double> _turn = CurvedAnimation(
    parent: _ctrl,
    curve: const Interval(0.15, 0.6, curve: Curves.easeOutBack),
  );
  late final Animation<double> _name = CurvedAnimation(
    parent: _ctrl,
    curve: const Interval(0.5, 0.85, curve: Curves.easeOut),
  );

  /// Sistemin açılış ekranındaki resimle (splash_key.xml) aynı boy.
  static const double _markSize = 165;

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) _ctrl.value = 1;
    _ctrl.forward().whenComplete(() {
      if (!mounted) return;
      setState(() {});
      widget.onIntroDone();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        // Sistemin açılış ekranıyla aynı renk; geçiş fark edilmez
        backgroundColor: AppColors.petrol,
        body: Semantics(
          label: tr('Yükleniyor'),
          child: SizedBox.expand(
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (BuildContext context, _) => Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  KontakBrandMark(size: _markSize, turn: _turn.value),
                  // İşaret tam ortada kalır, ad altına eklenir
                  Transform.translate(
                    offset: const Offset(0, _markSize / 2 + 34),
                    child: Opacity(
                      opacity: _name.value,
                      child: const ExcludeSemantics(
                        child: Text(
                          'Kontak',
                          style: TextStyle(
                            fontSize: 34,
                            height: 1.1,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1.2,
                            color: AppColors.onPetrol,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_ctrl.isCompleted)
                    Transform.translate(
                      offset: const Offset(0, _markSize / 2 + 82),
                      child: const SizedBox(
                        width: 120,
                        height: 3,
                        child: LinearProgressIndicator(
                          color: AppColors.signal,
                          backgroundColor: AppColors.petrolDeep,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
