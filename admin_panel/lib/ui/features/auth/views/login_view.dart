import 'package:flutter/material.dart';

import '../../../../data/services/auth_service.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../view_models/auth_view_model.dart';

/// Admin SPA authentication screen supporting Google Identity OIDC (`studio.`)
/// or Isolated Demo Mode (`builder.`).
class LoginView extends StatefulWidget {
  const LoginView({
    super.key,
    required this.viewModel,
    this.isDemoIsolated = false,
  });

  final AuthViewModel viewModel;
  final bool isDemoIsolated;

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  late final TextEditingController _urlController = TextEditingController(
    text: AuthService.detectDefaultBackendBaseUrl(),
  );
  final TextEditingController _emailController =
      TextEditingController(text: 'admin@flm33p.com');
  final TextEditingController _tokenController = TextEditingController();

  @override
  void dispose() {
    _urlController.dispose();
    _emailController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isDemo = widget.isDemoIsolated;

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
                                ? 'Entorno interactivo aislado (builder.) sin credenciales ni conexión al backend privado. Explora las 5 pestañas y los 4 sitios PRD.'
                                : 'Panel de Control Privado (studio.) protegido con Google OIDC y proxy Cloud Run IAM. Autentícate con tu Google ID Token.',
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
                                    'Demo Sandbox Offline',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Incluye planes guardados, bóveda cifrada simulada y los 4 sitios de ejemplo.',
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
                                      'Entrar en Modo Demo Offline (4 Sitios PRD)',
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else ...<Widget>[
                            TextField(
                              key: const Key('login_backend_url'),
                              controller: _urlController,
                              decoration: const InputDecoration(
                                labelText: 'Control Plane Proxy / Backend URL',
                                hintText: 'Vacío (same-origin) o http://localhost:8080',
                                prefixIcon: Icon(Icons.cloud_outlined),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              key: const Key('login_email'),
                              controller: _emailController,
                              decoration: const InputDecoration(
                                labelText: 'Email de Administrador',
                                prefixIcon: Icon(Icons.alternate_email),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              key: const Key('login_bearer_token'),
                              controller: _tokenController,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText:
                                    'Google OIDC ID Token (studio.)',
                                hintText: 'Pega aquí tu Google ID Token (opcional en localhost)',
                                prefixIcon: Icon(Icons.lock_outline),
                              ),
                            ),
                            if (vm.errorMessage != null) ...<Widget>[
                              const SizedBox(height: 12),
                              AdminStatusBanner(
                                message: vm.errorMessage!,
                                color: AdminColors.danger,
                                icon: Icons.error_outline,
                              ),
                            ],
                            const SizedBox(height: 20),
                            FilledButton.icon(
                              key: const Key('login_submit_button'),
                              onPressed: vm.isConnecting
                                  ? null
                                  : () {
                                      vm.submitSignIn(
                                        backendBaseUrl: _urlController.text,
                                        bearerToken: _tokenController.text,
                                        adminEmail: _emailController.text,
                                      );
                                    },
                              icon: vm.isConnecting
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.login),
                              label: Text(
                                vm.isConnecting
                                    ? 'Verificando conexión...'
                                    : 'Conectar al Control Plane',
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
