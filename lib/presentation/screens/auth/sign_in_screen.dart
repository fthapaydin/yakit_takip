import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_input_formatters.dart';
import '../../../core/validators/input_limits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/config/app_config.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/validators/app_validators.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/wide_layout.dart';
import 'forgot_password_screen.dart';
import 'sign_up_screen.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    await ref
        .read(authControllerProvider.notifier)
        .signIn(email: _emailCtrl.text, password: _passwordCtrl.text);
  }

  @override
  Widget build(BuildContext context) {
    final AuthState authState = ref.watch(authControllerProvider);
    final AppConfig cfg = ref.watch(appConfigProvider);
    final KontakTokens t = KontakTokens.of(context);

    void openAuthPage(Widget page) {
      ref.read(authControllerProvider.notifier).clearError();
      openPage<void>(context, page, dialogSize: kSmallDialog);
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Column(
          children: <Widget>[
            Container(
              width: double.infinity,
              color: t.hero,
              padding: EdgeInsets.fromLTRB(
                20,
                MediaQuery.paddingOf(context).top + 10,
                20,
                30,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (Navigator.of(context).canPop())
                    Transform.translate(
                      offset: const Offset(-12, 0),
                      child: const BackButton(color: AppColors.onPetrol),
                    )
                  else
                    const SizedBox(height: 34),
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      const KontakBrandMark(size: 58),
                      const SizedBox(width: 14),
                      Semantics(
                        header: true,
                        child: const Text(
                          'Kontak',
                          style: TextStyle(
                            fontSize: 38,
                            height: 1.1,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1.4,
                            color: AppColors.onPetrol,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 26, 20, 24),
                child: AutofillGroup(
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (authState.errorMessage != null) ...<Widget>[
                          NoticeBar(authState.errorMessage!),
                          const SizedBox(height: 14),
                        ],
                        TextFormField(
                          controller: _emailCtrl,
                          inputFormatters: limitTo(InputLimits.email),
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          autofillHints: const <String>[AutofillHints.username],
                          validator: AppValidators.validateEmail,
                          decoration: InputDecoration(labelText: tr('E-posta')),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _passwordCtrl,
                          inputFormatters: limitTo(InputLimits.password),
                          obscureText: _obscurePassword,
                          autofillHints: const <String>[AutofillHints.password],
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _submit(),
                          validator: (String? v) => (v == null || v.isEmpty)
                              ? tr('Şifre girin.')
                              : null,
                          decoration: InputDecoration(
                            labelText: tr('Şifre'),
                            suffixIcon: ObscureToggle(
                              obscured: _obscurePassword,
                              onChanged: (bool v) =>
                                  setState(() => _obscurePassword = v),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        BusyButton(
                          label: tr('Giriş yap'),
                          busy: authState.isSubmitting,
                          onPressed: _submit,
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton(
                          onPressed: authState.isSubmitting
                              ? null
                              : () => openAuthPage(const SignUpScreen()),
                          child: Text(tr('Hesap oluştur')),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          children: <Widget>[
                            TextButton(
                              onPressed: () =>
                                  openAuthPage(const ForgotPasswordScreen()),
                              child: Text(tr('Şifremi unuttum')),
                            ),
                            if (AppConfig.offersServer())
                              TextButton(
                                onPressed: () => showKontakSheet<void>(
                                  context,
                                  (_) => const _DataSourceSheet(),
                                ),
                                child: Text(
                                  cfg.mode == DataBackendMode.localSecure
                                      ? tr('Kayıtlar: bu cihaz')
                                      : tr('Kayıtlar: sunucu'),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DataSourceSheet extends ConsumerStatefulWidget {
  const _DataSourceSheet();

  @override
  ConsumerState<_DataSourceSheet> createState() => _DataSourceSheetState();
}

class _DataSourceSheetState extends ConsumerState<_DataSourceSheet> {
  late final TextEditingController _url;
  late DataBackendMode _mode;
  String? _error;

  @override
  void initState() {
    super.initState();
    final AppConfig cfg = ref.read(appConfigProvider);
    _mode = cfg.mode;
    _url = TextEditingController(text: cfg.apiBaseUrl);
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _apply() {
    final String url = _url.text.trim();
    if (_mode == DataBackendMode.remoteApi) {
      final String? err = AppConfig.validateApiBaseUrl(url);
      if (err != null) {
        setState(() => _error = err);
        return;
      }
    }
    ref.read(appConfigProvider.notifier).updateMode(_mode, apiBaseUrl: url);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => SheetBody(
    title: tr('Kayıtlar nerede dursun?'),
    error: _error,
    submitLabel: tr('Tamam'),
    onSubmit: _apply,
    children: <Widget>[
      KontakTrackTabs<DataBackendMode>(
        selected: _mode,
        onChanged: (DataBackendMode m) => setState(() {
          _mode = m;
          _error = null;
        }),
        options: <KontakTabOption<DataBackendMode>>[
          KontakTabOption<DataBackendMode>(
            value: DataBackendMode.localSecure,
            label: tr('Bu cihaz'),
          ),
          KontakTabOption<DataBackendMode>(
            value: DataBackendMode.remoteApi,
            label: tr('Sunucu'),
          ),
        ],
      ),
      if (_mode == DataBackendMode.remoteApi)
        TextField(
          controller: _url,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: InputDecoration(labelText: tr('Sunucu adresi')),
        ),
    ],
  );
}
