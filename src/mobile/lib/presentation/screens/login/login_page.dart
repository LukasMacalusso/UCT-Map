import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/datasources/auth_remote_ds.dart';
import '../../../domain/repositories/auth_repository.dart';

// Pantalla de login: valida el formulario y autentica contra el backend.
class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    this.authRepository,
    this.oauthRepository,
    this.registrationRepository,
  });

  /// Auth a usar; por defecto, el backend real.
  final AuthRepository? authRepository;
  final OAuthRepository? oauthRepository;
  final RegistrationRepository? registrationRepository;

  static final uctEmail = RegExp(
    r'^[^@\s]+@([a-z0-9-]+\.)*uct\.cl$',
    caseSensitive: false,
  );

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  static final _registrationEmail = RegExp(
    r'^[a-z0-9._%+-]+@(?:uct\.cl|alu\.uct\.cl)$',
    caseSensitive: false,
  );
  static const _passwordRequirements =
      'Mínimo 6 caracteres, con mayúscula, minúscula, número y carácter especial.';

  var _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _registering = false;
  bool _obscureConfirmation = true;
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;
  late final AuthRepository _repo;
  late final RegistrationRepository _registrationRepo =
      widget.registrationRepository ?? AuthRemoteDataSource();

  @override
  void initState() {
    super.initState();
    _repo = widget.authRepository ?? AuthRemoteDataSource();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _confirmCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (_registering) {
      await _register();
    } else {
      await _authenticate(
        () => _repo.login(email: _emailCtrl.text, password: _passCtrl.text),
      );
    }
  }

  Future<void> _authenticate(Future<AuthLoginResult?> Function() signIn) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await signIn();
      if (!mounted || result == null) return;
      Navigator.pop(context, {
        'ok': true,
        'email': result.email,
        'userId': result.userId,
        'token': result.token,
      });
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Ocurrió un error inesperado. Intenta de nuevo.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _switchMode() {
    FocusScope.of(context).unfocus();
    _passCtrl.clear();
    _confirmCtrl.clear();
    _nameCtrl.clear();
    setState(() {
      _formKey = GlobalKey<FormState>();
      _registering = !_registering;
      _obscure = true;
      _obscureConfirmation = true;
      _error = null;
    });
  }

  Future<void> _register() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _registrationRepo.register(
        name: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
      );
      if (!mounted) return;
      _switchMode();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cuenta creada. Ahora inicia sesión.')),
      );
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'No se pudo crear la cuenta. Intenta de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  InputDecoration _fieldDecoration({
    required String hint,
    required IconData icon,
    Widget? suffix,
    String? helperText,
  }) {
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
      borderSide: BorderSide(color: AppColors.fieldBorder),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppColors.hint),
      helperText: helperText,
      helperMaxLines: 4,
      errorMaxLines: 4,
      prefixIconConstraints: const BoxConstraints(minWidth: 56, minHeight: 48),
      prefixIcon: Icon(icon, color: AppColors.subtitle),
      suffixIconConstraints: const BoxConstraints(minWidth: 56, minHeight: 48),
      suffixIcon: suffix,
      border: border,
      enabledBorder: border,
    );
  }

  Widget _visibilityToggle(bool obscure, VoidCallback toggle) => IconButton(
    tooltip: obscure ? 'Mostrar' : 'Ocultar',
    onPressed: toggle,
    icon: Icon(
      obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
    ),
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 14,
        color: AppColors.ink,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final from = ModalRoute.of(context)?.settings.arguments as String?;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          key: ValueKey(_registering),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (Navigator.canPop(context)) ...[
                      IconButton(
                        icon: const Icon(
                          Icons.arrow_back,
                          color: AppColors.uctBlue,
                        ),
                        tooltip: 'Volver',
                        onPressed: _loading
                            ? null
                            : _registering
                            ? _switchMode
                            : () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: AppColors.uctYellow,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.location_on,
                        color: AppColors.uctBlue,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'UCT MAP',
                        style: TextStyle(
                          color: AppColors.uctBlue,
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Idioma',
                      onPressed: () {},
                      icon: const Icon(
                        Icons.language,
                        color: AppColors.ink,
                        size: 26,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24, color: AppColors.fieldBorder),
                SizedBox(height: _registering ? 16 : 28),
                Center(
                  child: Container(
                    width: _registering ? 64 : 96,
                    height: _registering ? 64 : 96,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.uctYellow.withValues(alpha: 0.55),
                          blurRadius: 40,
                          spreadRadius: 12,
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.explore_outlined,
                      color: AppColors.uctBlue,
                      size: _registering ? 32 : 46,
                    ),
                  ),
                ),
                SizedBox(height: _registering ? 16 : 20),
                Text(
                  _registering ? 'Crea tu cuenta' : 'Inicia Sesión',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _registering
                      ? 'Usa tu correo institucional UCT'
                      : from == null
                      ? 'Explora y navega por el campus de forma fácil'
                      : 'Para acceder a $from inicia sesión',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    color: AppColors.subtitle,
                  ),
                ),
                SizedBox(height: _registering ? 20 : 28),
                if (_registering) ...[
                  _label('Nombre completo'),
                  TextFormField(
                    controller: _nameCtrl,
                    readOnly: _loading,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: _fieldDecoration(
                      hint: 'Ej. Juan Pérez',
                      icon: Icons.person_outline,
                    ),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'Ingresa tu nombre completo'
                        : null,
                  ),
                  const SizedBox(height: 16),
                ],
                _label('Correo Electrónico'),
                TextFormField(
                  controller: _emailCtrl,
                  readOnly: _loading,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  decoration: _fieldDecoration(
                    hint: 'usuario@uct.cl',
                    icon: Icons.mail_outlined,
                  ),
                  validator: (v) {
                    final value = v?.trim() ?? '';
                    if (value.isEmpty) return 'Ingresa tu correo';
                    final pattern = _registering
                        ? _registrationEmail
                        : LoginPage.uctEmail;
                    if (!pattern.hasMatch(value)) {
                      return 'Usa tu correo UCT (ej. usuario@uct.cl o usuario@alu.uct.cl)';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                _label('Contraseña'),
                TextFormField(
                  controller: _passCtrl,
                  readOnly: _loading,
                  obscureText: _obscure,
                  textInputAction: _registering
                      ? TextInputAction.next
                      : TextInputAction.done,
                  decoration: _fieldDecoration(
                    hint: '••••••••',
                    icon: Icons.lock_outlined,
                    helperText: _registering ? _passwordRequirements : null,
                    suffix: _visibilityToggle(
                      _obscure,
                      () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  validator: (v) {
                    final value = v ?? '';
                    if (value.isEmpty) return 'Ingresa tu contraseña';
                    if (value.length < 6) return 'Mínimo 6 caracteres';
                    if (_registering &&
                        ![
                          '[A-Z]',
                          '[a-z]',
                          '[0-9]',
                          '[^a-zA-Z0-9]',
                        ].every((pattern) => RegExp(pattern).hasMatch(value))) {
                      return _passwordRequirements;
                    }
                    return null;
                  },
                  onFieldSubmitted: _registering ? null : (_) => _submit(),
                ),
                if (_registering) ...[
                  const SizedBox(height: 16),
                  _label('Confirmar contraseña'),
                  TextFormField(
                    controller: _confirmCtrl,
                    readOnly: _loading,
                    obscureText: _obscureConfirmation,
                    textInputAction: TextInputAction.done,
                    decoration: _fieldDecoration(
                      hint: '••••••••',
                      icon: Icons.lock_outlined,
                      suffix: _visibilityToggle(
                        _obscureConfirmation,
                        () => setState(
                          () => _obscureConfirmation = !_obscureConfirmation,
                        ),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Confirma tu contraseña';
                      }
                      if (value != _passCtrl.text) {
                        return 'Las contraseñas no coinciden';
                      }
                      return null;
                    },
                    onFieldSubmitted: (_) => _submit(),
                  ),
                ],
                const SizedBox(height: 24),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                if (!_registering)
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('¿No tienes cuenta?'),
                      TextButton(
                        onPressed: _loading ? null : _switchMode,
                        child: const Text('Regístrate'),
                      ),
                    ],
                  ),
                ElevatedButton(
                  onPressed: _loading ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    backgroundColor: AppColors.uctBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _loading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _registering ? 'Registrarse' : 'Iniciar Sesión',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
                // Mostrar cuando estén conectados el proveedor y la sesión Identity.
                /*
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _loading || widget.oauthRepository == null
                      ? null
                      : () => _authenticate(widget.oauthRepository!.signIn),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    foregroundColor: AppColors.uctBlue,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.open_in_browser),
                  label: const Text(
                    'Continuar con cuenta externa',
                    textAlign: TextAlign.center,
                  ),
                ),
                if (widget.oauthRepository == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Acceso externo aún no disponible.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: AppColors.subtitle),
                    ),
                  ),
                */
                SizedBox(height: _registering ? 20 : 12),
                ElevatedButton(
                  onPressed: _loading
                      ? null
                      : _registering
                      ? _switchMode
                      : () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    _registering ? 'Ya tengo cuenta' : 'Volver',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
