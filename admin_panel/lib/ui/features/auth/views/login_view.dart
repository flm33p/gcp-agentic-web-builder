import 'package:flutter/material.dart';

import '../../../../data/services/auth_service.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../view_models/auth_view_model.dart';

/// Admin SPA authentication screen supporting Google Identity Services (`studio.`)
/// or Isolated Demo Mode (`builder.`), with zero static bearer tokens.
class LoginView extends StatefulWidget {
  const LoginView({
    super.key,
    required this.viewModel,
    this.isDemoIsolated,
  });

  final AuthViewModel viewModel;
  final bool? isDemoIsolated;

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  late final TextEditingController _localUrlController = TextEditingController(
    text: AuthService.isLocalBackendUrl(AuthService.detectDefaultBackendBaseUrl())
        ? AuthService.detectDefaultBackendBaseUrl()
        : 'http://localhost:8080',
  );

  @override
  void initState() {
    super.initState();
    if (widget.isDemoIsolated != true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.viewModel.loadAuthConfig();
      });
    }
  }

  @override
  void dispose() {
    _localUrlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AdminStudioBackdrop(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: ListenableBuilder(
                listenable: widget.viewModel,
                builder: (BuildContext context, _) {
                  final AuthViewModel vm = widget.viewModel;
                  final bool isDemo = widget.isDemoIsolated ?? vm.isDemoIsolated;
                  final bool missingClientId =
                      vm.authConfig != null &&
                      vm.resolvedGoogleClientId.isEmpty;

                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              const AdminBrandMark(),
                              AdminTagChip(
                                label: isDemo ? 'builder · Demo' : 'studio · Privado',
                                icon: isDemo
                                    ? Icons.science_outlined
                                    : Icons.shield_outlined,
                                color: isDemo
                                    ? AdminColors.warning
                                    : AdminColors.accent,
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'AI Web & Portfolio Engine',
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AdminColors.textPrimary,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isDemo
                                ? 'Entorno de demostración sin conexión al backend.'
                                : 'Panel de administración privado.',
                            style: const TextStyle(
                              color: AdminColors.textMuted,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 22),
                          if (isDemo)
                            AdminAccentFrame(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  const Text(
                                    'Demo sin conexión',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Incluye planes y sitios de ejemplo.',
                                    style: TextStyle(
                                      color: AdminColors.textMuted,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  FilledButton.icon(
                                    key: const Key('login_demo_button'),
                                    onPressed: () => vm.enterDemoMode(),
                                    icon: const Icon(Icons.science_outlined),
                                    label: const Text(
                                      'Entrar en la demo',
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else ...<Widget>[
                            AdminAccentFrame(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  const Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: <Widget>[
                                      Icon(
                                        Icons.verified_user_outlined,
                                        color: AdminColors.accent,
                                        size: 18,
                                      ),
                                      Text(
                                        'Acceso de administrador',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (missingClientId) ...<Widget>[
                                    const SizedBox(height: 10),
                                    const AdminStatusBanner(
                                      message:
                                          'Falta configurar el inicio de sesión con Google.',
                                      color: AdminColors.warning,
                                      icon: Icons.info_outline,
                                    ),
                                  ],
                                  const SizedBox(height: 14),
                                  if (vm.passkeyAvailable) ...<Widget>[
                                    FilledButton.icon(
                                      key: const Key('login_passkey_button'),
                                      onPressed: vm.isConnecting
                                          ? null
                                          : () => vm.signInWithPasskey(),
                                      icon: const Icon(Icons.fingerprint),
                                      label: const Text('Entrar con passkey'),
                                    ),
                                    const SizedBox(height: 10),
                                  ],
                                  Builder(
                                    builder: (BuildContext context) {
                                      final Widget icon = vm.isConnecting
                                          ? const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(Icons.account_circle_outlined);
                                      final Widget label = Text(
                                        vm.isConnecting
                                            ? 'Conectando...'
                                            : 'Entrar con Google',
                                      );
                                      final VoidCallback? onPressed =
                                          vm.isConnecting
                                              ? null
                                              : () => vm.signInWithGoogle();
                                      return vm.passkeyAvailable
                                          ? OutlinedButton.icon(
                                              key: const Key('login_google_button'),
                                              onPressed: onPressed,
                                              icon: icon,
                                              label: label,
                                            )
                                          : FilledButton.icon(
                                              key: const Key('login_google_button'),
                                              onPressed: onPressed,
                                              icon: icon,
                                              label: label,
                                            );
                                    },
                                  ),
                                ],
                              ),
                            ),
                            if (vm.errorMessage != null) ...<Widget>[
                              const SizedBox(height: 12),
                              AdminStatusBanner(
                                key: const Key('login_error_banner'),
                                message: vm.errorMessage!,
                                color: AdminColors.danger,
                                icon: Icons.error_outline,
                              ),
                            ],
                            const SizedBox(height: 14),
                            Container(
                              decoration: BoxDecoration(
                                color: AdminColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AdminColors.borderSubtle),
                              ),
                              child: Material(
                                type: MaterialType.transparency,
                                child: ExpansionTile(
                                  key: const Key('login_local_dev_expansion'),
                                  initiallyExpanded: false,
                                  title: const Text(
                                    'Desarrollo local',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AdminColors.textSecondary,
                                    ),
                                  ),
                                  children: <Widget>[
                                    TextField(
                                      key: const Key('login_backend_url'),
                                      controller: _localUrlController,
                                      decoration: const InputDecoration(
                                        labelText: 'Backend FastAPI local',
                                        hintText: 'http://localhost:8080',
                                        prefixIcon: Icon(Icons.computer_outlined),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: OutlinedButton.icon(
                                        key: const Key('login_local_connect_button'),
                                        onPressed: vm.isConnecting
                                            ? null
                                            : () => vm.signInLocalBackend(
                                                  backendBaseUrl:
                                                      _localUrlController.text,
                                                ),
                                        icon: const Icon(Icons.link, size: 16),
                                        label: const Text('Conectar a Backend Local'),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}