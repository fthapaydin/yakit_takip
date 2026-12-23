import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../domain/entities/app_user.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/kontak_widgets.dart';

/// Adresin sahibi olduğunu gösteren 6 haneli kod; girilene kadar sunucuda
/// hesap açılmaz (spec 23 §1).
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key, required this.pending});

  final EmailCodeRequired pending;

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final bool ok = await ref
        .read(authControllerProvider.notifier)
        .verifyEmail(ticket: widget.pending.ticket, code: _code.text);
    if (!mounted || !ok) return;
    Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
  }

  Future<void> _resend() async {
    final bool ok = await ref
        .read(authControllerProvider.notifier)
        .resendCode(widget.pending.ticket);
    if (!mounted || !ok) return;
    _code.clear();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(tr('Yeni kod gönderildi.'))));
  }

  @override
  Widget build(BuildContext context) {
    final AuthState auth = ref.watch(authControllerProvider);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(tr('E-postanızı doğrulayın')),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (auth.errorMessage != null) ...<Widget>[
                NoticeBar(auth.errorMessage!),
                const SizedBox(height: 14),
              ],
              Text(
                tr(
                  '{0} adresine 6 haneli bir kod gönderdik. {1} dakika geçerli.',
                  <Object?>[widget.pending.email, widget.pending.minutes],
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _code,
                autofocus: true,
                keyboardType: TextInputType.number,
                autofillHints: const <String>[AutofillHints.oneTimeCode],
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                validator: (String? v) =>
                    (v?.length ?? 0) == 6 ? null : tr('6 haneyi yazın.'),
                decoration: InputDecoration(labelText: tr('Kod')),
              ),
              const SizedBox(height: 20),
              BusyButton(
                label: tr('Doğrula'),
                busy: auth.isSubmitting,
                onPressed: _submit,
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: auth.isSubmitting ? null : _resend,
                child: Text(tr('Kodu yeniden gönder')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
