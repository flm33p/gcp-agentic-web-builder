import 'package:flutter/material.dart';

import '../../../../data/services/auth_service.dart';
import '../../../core/theme/admin_theme.dart';
import '../view_models/auth_view_model.dart';

/// Private Admin SPA authentication screen supporting Firebase/OAuth JWT & Bearer Token.
class LoginView extends StatefulWidget {
  const LoginView({
    super.key,
    required this.viewModel,
  });

  final AuthViewModel viewModel;

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  late final TextEditingController _urlController = TextEditingController(
    text: AuthService.detectDefaultBackendBaseUrl(),
  );
  final TextEditingController _emailController =
      TextEditingController(text: 'admin@tudominio.com');
  final TextEditingController _tokenController =
      TextEditingController(text: 'dev-mcp-admin-token');
  final TextEditingController _jwtController = TextEditingController();

  @override
  void dispose() {
    _urlController.dispose();
    _emailController.dispose();
    _tokenController.dispose();
    _jwtController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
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
                        const Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            AdminTagChip(
                              label: 'Control Plane Privado',
                              icon: Icons.shield_outlined,
                              color: AdminColors.primary,
                            ),
                            AdminTagChip(
                              label: '\$0.00 / mes Free Tier',
                              icon: Icons.savings_outlined,
                              color: AdminColors.accent,
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'AI Web & Portfolio Engine',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Panel SPA en Flutter Web aislado del Plano de Datos público. Autentícate con Firebase/Google OAuth JWT o con tu Bearer Token de Control Plane.',
                          style: TextStyle(color: AdminColors.textMuted),
                        ),
                        const SizedBox(height: 20),
                        SegmentedButton<AdminAuthProvider>(
                          segments: const <ButtonSegment<AdminAuthProvider>>[
                            ButtonSegment<AdminAuthProvider>(
                              value: AdminAuthProvider.firebaseGoogleOAuth,
                              label: Text('OAuth JWT / Firebase'),
                              icon: Icon(Icons.verified_user_outlined),
                            ),
                            ButtonSegment<AdminAuthProvider>(
                              value: AdminAuthProvider.bearerToken,
                              label: Text('Bearer Token'),
                              icon: Icon(Icons.key_outlined),
                            ),
                          ],
                          selected: <AdminAuthProvider>{vm.selectedProvider},
                          onSelectionChanged: (Set<AdminAuthProvider> next) {
                            vm.selectProvider(next.first);
                          },
                        ),
                        const SizedBox(height: 18),
                        TextField(
                          key: const Key('login_backend_url'),
                          controller: _urlController,
                          decoration: const InputDecoration(
                            labelText: 'FastAPI Backend URL',
                            hintText: 'https://tu-cloud-run-url.run.app',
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
                            labelText: 'Control Plane Bearer Token (MCP_ADMIN_TOKEN)',
                            prefixIcon: Icon(Icons.lock_outline),
                          ),
                        ),
                        if (vm.selectedProvider ==
                            AdminAuthProvider.firebaseGoogleOAuth) ...<Widget>[
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('login_oauth_jwt'),
                            controller: _jwtController,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'Firebase / Google OAuth ID Token (JWT opcional)',
                              hintText: 'eyJhbGciOiJSUzI1NiIs...',
                              prefixIcon: Icon(Icons.badge_outlined),
                            ),
                          ),
                        ],
                        if (vm.errorMessage != null) ...<Widget>[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AdminColors.danger.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AdminColors.danger.withValues(alpha: 0.5),
                              ),
                            ),
                            child: Text(
                              vm.errorMessage!,
                              style: const TextStyle(color: AdminColors.danger),
                            ),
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
                                    oauthJwt: _jwtController.text,
                                  );
                                },
                          icon: vm.isConnecting
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.login),
                          label: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              vm.isConnecting
                                  ? 'Verificando conexión...'
                                  : 'Conectar al Control Plane',
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          key: const Key('login_demo_button'),
                          onPressed: () => vm.enterDemoMode(
                            backendBaseUrl: _urlController.text,
                          ),
                          icon: const Icon(Icons.science_outlined),
                          label: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text('Entrar en Modo Demo Offline (4 Sitios PRD)'),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
