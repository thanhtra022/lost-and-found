import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/department_helper.dart';
import '../auth_notifier.dart';
import '../auth_state.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Login Form
  final _loginFormKey = GlobalKey<FormState>();
  final _loginEmailController = TextEditingController();
  final _loginPasswordController = TextEditingController();
  bool _obscureLoginPassword = true;
  Timer? _loginLockTimer;
  int _loginLockSeconds = 0;

  // Register Form
  final _registerFormKey = GlobalKey<FormState>();
  final _registerEmailController = TextEditingController();
  final _registerPasswordController = TextEditingController();
  final _registerFullNameController = TextEditingController();
  final _registerPhoneController = TextEditingController();
  final _registerUserCodeController = TextEditingController();
  String? _selectedDepartment;
  bool _obscureRegisterPassword = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _loginEmailController.dispose();
    _loginPasswordController.dispose();
    _registerEmailController.dispose();
    _registerPasswordController.dispose();
    _registerFullNameController.dispose();
    _registerPhoneController.dispose();
    _registerUserCodeController.dispose();
    _loginLockTimer?.cancel();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Vui lòng nhập email trường';
    }
    final email = value.trim().toLowerCase();
    if (!email.endsWith('@caothang.edu.vn')) {
      return 'Email phải có đuôi @caothang.edu.vn';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Vui lòng nhập mật khẩu';
    }
    if (value.length < 8) {
      return 'Mật khẩu phải từ 8 ký tự trở lên';
    }
    if (!RegExp(r'[A-Za-z]').hasMatch(value) || !RegExp(r'\d').hasMatch(value)) {
      return 'Mật khẩu phải chứa cả chữ và số';
    }
    if (value.contains(' ')) {
    return 'Mật khẩu không được chứa dấu cách';
  }
    return null;
  }

  String? _validatePhone(String? value) {
  if (value == null || value.trim().isEmpty) {
    return null; // Cho phép bỏ trống
  }

  final phone = value.trim();
  if (!RegExp(r'^0\d{9}$').hasMatch(phone)) {
    return 'Số điện thoại phải gồm 10 chữ số và bắt đầu bằng 0';
  }

  return null;
}

  void _showOtpBottomSheet(String email) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _OtpVerificationSheet(email: email),
    );
  }

    void _startLoginLockCountdown(int seconds) {
    _loginLockTimer?.cancel();

    setState(() {
      _loginLockSeconds = seconds;
    });

    _loginLockTimer = Timer.periodic(
      const Duration(seconds: 1),
      (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }

        setState(() {
          if (_loginLockSeconds > 0) {
            _loginLockSeconds--;
          } else {
            timer.cancel();
          }
        });
      },
    );
  }

  String _formatLoginLockCountdown() {
    final minutes = _loginLockSeconds ~/ 60;
    final seconds = _loginLockSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> _handleLogin() async {
    if (!_loginFormKey.currentState!.validate()) return;

    final success = await ref.read(authNotifierProvider.notifier).login(
          _loginEmailController.text.trim(),
          _loginPasswordController.text,
        );

    if (success && mounted) {
      context.go('/home');
    }
  }

  Future<void> _handleRegister() async {
    if (!_registerFormKey.currentState!.validate()) return;

    final email = _registerEmailController.text.trim();
    final success = await ref.read(authNotifierProvider.notifier).register(
          email: email,
          password: _registerPasswordController.text,
          fullName: _registerFullNameController.text.trim(),
          phone: _registerPhoneController.text.trim(),
          userCode: _registerUserCodeController.text.trim(),
          department: _selectedDepartment?.trim() ?? '',
        );

    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đăng ký tài khoản thành công! Vui lòng đăng nhập.'),
          backgroundColor: AppColors.success,
        ),
      );
      // Tự động điền email sang form đăng nhập và chuyển tab Đăng nhập
      _loginEmailController.text = email;
      _loginPasswordController.text = _registerPasswordController.text;
      _tabController.animateTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);

    // Lắng nghe trạng thái mở OTP khi gặp 403 EMAIL_NOT_VERIFIED
    ref.listen<AuthState>(authNotifierProvider, (previous, next) {
      if (next.requiresOtp && next.pendingEmail != null && previous?.requiresOtp != true) {
        _showOtpBottomSheet(next.pendingEmail!);
      }
      if (next.errorMessage != null && next.status == AuthStatus.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next.errorMessage!),
            backgroundColor: AppColors.error,
          ),
        );
      }
      if (next.errorCode == 'LOGIN_LOCKED' &&
        previous?.retryAfterSeconds != next.retryAfterSeconds) {
        _startLoginLockCountdown(next.retryAfterSeconds ?? 300);
      }
    });

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: AppColors.primary,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Quay lại',
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
            }
          },
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            //const SizedBox(height: 8),
            Center(
              child: Image.asset(
                'assets/images/logo_lost_found.png',
                width: 120,
                height: 120,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'ĐỒ THẤT LẠC CAO THẮNG',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Cổng quản lý đồ vật thất lạc dành cho sinh viên & giảng viên',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),

              // Segmented Capsule Switch Đăng nhập / Đăng ký
              Container(
                height: 48,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: TabBar(
                  controller: _tabController,
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  indicator: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withOpacity(0.2),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  labelColor: Colors.white,
                  unselectedLabelColor: const Color(0xFF64748B),
                  labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  tabs: const [
                    Tab(text: 'Đăng nhập'),
                    Tab(text: 'Đăng ký'),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // TabView Content
              SizedBox(
                height: 520,
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    // Tab 1: Đăng nhập
                    _buildLoginForm(authState),
                    // Tab 2: Đăng ký
                    _buildRegisterForm(authState),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildField({
    required String label,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF334155),
          ),
        ),
        const SizedBox(height: 6),
        child,
        const SizedBox(height: 14),
      ],
    );
  }

  Widget _buildLoginForm(AuthState state) {
    return Form(
      key: _loginFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildField(
            label: 'Email trường Cao Thắng',
            child: TextFormField(
              controller: _loginEmailController,
              keyboardType: TextInputType.emailAddress,
              validator: _validateEmail,
              decoration: const InputDecoration(
                hintText: 'mssv@caothang.edu.vn',
                prefixIcon: Icon(Icons.email_outlined),
              ),
            ),
          ),
          _buildField(
            label: 'Mật khẩu',
            child: TextFormField(
              controller: _loginPasswordController,
              obscureText: _obscureLoginPassword,
              validator: (v) => v == null || v.isEmpty ? 'Vui lòng nhập mật khẩu' : null,
              decoration: InputDecoration(
                hintText: 'Nhập mật khẩu',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(_obscureLoginPassword ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _obscureLoginPassword = !_obscureLoginPassword),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                _showForgotPasswordDialog();
              },
              child: const Text('Quên mật khẩu?'),
            ),
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed:
                state.isLoading || _loginLockSeconds > 0
                    ? null
                    : _handleLogin,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: AppColors.primary,
            ),
            child: state.isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2.5,
                    ),
                  )
                : Text(
                    _loginLockSeconds > 0
                        ? 'Thử lại sau ${_formatLoginLockCountdown()}'
                        : 'Đăng nhập',
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRegisterForm(AuthState state) {
    return Form(
      key: _registerFormKey,
      child: ListView(
        padding: const EdgeInsets.only(top: 4, bottom: 20),
        children: [
          _buildField(
            label: 'Họ và tên *',
            child: TextFormField(
              controller: _registerFullNameController,
              validator: (v) => v == null || v.trim().length < 2 ? 'Họ và tên tối thiểu 2 ký tự' : null,
              decoration: const InputDecoration(
                hintText: 'Nguyễn Văn A',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
          ),
          _buildField(
            label: 'Email trường *',
            child: TextFormField(
              controller: _registerEmailController,
              keyboardType: TextInputType.emailAddress,
              validator: _validateEmail,
              decoration: const InputDecoration(
                hintText: 'mssv@caothang.edu.vn',
                prefixIcon: Icon(Icons.email_outlined),
              ),
            ),
          ),
          _buildField(
            label: 'Mật khẩu (≥ 8 ký tự, chữ & số) *',
            child: TextFormField(
              controller: _registerPasswordController,
              obscureText: _obscureRegisterPassword,
              validator: _validatePassword,
              decoration: InputDecoration(
                hintText: 'Nhập mật khẩu',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(_obscureRegisterPassword ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _obscureRegisterPassword = !_obscureRegisterPassword),
                ),
              ),
            ),
          ),
          _buildField(
            label: 'Mã số SV / Cán bộ (MSSV)',
            child: TextFormField(
              controller: _registerUserCodeController,
              decoration: const InputDecoration(
                hintText: 'Ví dụ: 0306211001',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
            ),
          ),
          _buildField(
            label: 'Số điện thoại',
            child: TextFormField(
              controller: _registerPhoneController,
              keyboardType: TextInputType.phone,
              validator: _validatePhone,
              decoration: const InputDecoration(
                hintText: 'Ví dụ: 0901234567',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
            ),
          ),
          _buildField(
            label: 'Khoa trực thuộc',
            child: DropdownButtonFormField<String>(
              initialValue: _selectedDepartment,
              isExpanded: true,
              decoration: const InputDecoration(
                hintText: 'Chọn khoa trực thuộc',
                prefixIcon: Icon(Icons.apartment_outlined),
              ),
              items: DepartmentHelper.departments.map((dept) {
                return DropdownMenuItem<String>(
                  value: dept,
                  child: Text(dept, style: const TextStyle(fontSize: 14)),
                );
              }).toList(),
              onChanged: (val) {
                setState(() => _selectedDepartment = val);
              },
            ),
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: state.isLoading ? null : _handleRegister,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: AppColors.secondary,
            ),
            child: state.isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                  )
                : const Text(
                    'Đăng ký tài khoản',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
          ),
        ],
      ),
    );
  }

  void _showForgotPasswordDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _ForgotPasswordDialog(
        initialEmail: _loginEmailController.text.trim(),
        onSuccess: (email, newPassword) {
          _loginEmailController.text = email;
          _loginPasswordController.text = newPassword;
          _tabController.animateTo(0);
          ref.read(authNotifierProvider.notifier).clearOtpRequirement();
        },
      ),
    );
  }
}

class _ForgotPasswordDialog extends ConsumerStatefulWidget {
  final String initialEmail;
  final void Function(String email, String newPassword) onSuccess;

  const _ForgotPasswordDialog({
    required this.initialEmail,
    required this.onSuccess,
  });

  @override
  ConsumerState<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends ConsumerState<_ForgotPasswordDialog> {
  int _step = 1; // 1: Nhập email, 2: Xác thực OTP, 3: Đặt lại mật khẩu
  String? _resetToken;
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _formKeyStep1 = GlobalKey<FormState>();
  final _formKeyStep2 = GlobalKey<FormState>();
  final _formKeyStep3 = GlobalKey<FormState>();

  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;
  String? _errorMessage;
  int _countdown = 60;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.initialEmail.isNotEmpty) {
      _emailController.text = widget.initialEmail;
    }
  }

  void _startCountdown() {
    setState(() => _countdown = 60);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdown > 0) {
        setState(() => _countdown--);
      } else {
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _emailController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Vui lòng nhập email trường';
    }
    final email = value.trim().toLowerCase();
    if (!email.endsWith('@caothang.edu.vn')) {
      return 'Email phải có đuôi @caothang.edu.vn';
    }
    return null;
  }

    String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Vui lòng nhập mật khẩu';
    }
    if (value.length < 8) {
      return 'Mật khẩu phải từ 8 ký tự trở lên';
    }
    if (!RegExp(r'[A-Za-z]').hasMatch(value) || !RegExp(r'\d').hasMatch(value)) {
      return 'Mật khẩu phải chứa cả chữ và số';
    }
    if (RegExp(r'\s').hasMatch(value)) {
      return 'Mật khẩu không được chứa khoảng trắng';
    }
    return null;
  }

    Future<void> _handleSendOtp() async {
    final isResend = _step != 1;
    if (_step == 1) {
      if (!(_formKeyStep1.currentState?.validate() ?? false)) return;
    } else {
      final emailErr = _validateEmail(_emailController.text.trim());
      if (emailErr != null) {
        setState(() => _errorMessage = emailErr);
        return;
      }
    }
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final email = _emailController.text.trim();
    final result = await ref.read(authRepositoryProvider).forgotPassword(email: email);

    if (!mounted) return;
    setState(() => _isLoading = false);

    result.when(
      success: (msg) {
        setState(() {
          _step = 2;
          _otpController.clear();
          _errorMessage = null;
        });
        _startCountdown();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isResend
                    ? 'Đã gửi lại mã OTP về email của bạn!'
                    : 'Đã gửi mã OTP về email của bạn!',
              ),
              backgroundColor: AppColors.primary,
            ),
          );
        }
      },
      failure: (error) {
        setState(() => _errorMessage = error.message);
      },
    );
  }

  Future<void> _handleVerifyOtp() async {
    if (!(_formKeyStep2.currentState?.validate() ?? false)) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final email = _emailController.text.trim();
    final code = _otpController.text.trim();

    final verifyResult = await ref.read(authRepositoryProvider).verifyResetCode(
          email: email,
          code: code,
        );

    if (!mounted) return;
    setState(() => _isLoading = false);

    verifyResult.when(
      success: (resetToken) {
        setState(() {
          _resetToken = resetToken;
          _step = 3;
          _errorMessage = null;
        });
      },
      failure: (error) {
        setState(() => _errorMessage = error.message);
      },
    );
  }

  Future<void> _handleResetPassword() async {
    if (!(_formKeyStep3.currentState?.validate() ?? false)) return;
    if (_resetToken == null) {
      setState(() => _errorMessage = 'Phiên xác thực đã hết hạn, vui lòng gửi lại mã OTP');
      return;
    }
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final email = _emailController.text.trim();
    final newPassword = _newPasswordController.text;

    final resetResult = await ref.read(authRepositoryProvider).resetPassword(
          resetToken: _resetToken!,
          newPassword: newPassword,
        );

    if (!mounted) return;
    setState(() => _isLoading = false);

    resetResult.when(
      success: (msg) {
        Navigator.pop(context);
        widget.onSuccess(email, newPassword);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đặt lại mật khẩu thành công! Bạn có thể đăng nhập ngay.'),
            backgroundColor: AppColors.success,
          ),
        );
      },
      failure: (error) {
        setState(() => _errorMessage = error.message);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Step 1: Nhập email trường
    if (_step == 1) {
      return AlertDialog(
        title: const Text('Quên mật khẩu', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Form(
          key: _formKeyStep1,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Nhập email trường Cao Thắng để nhận mã OTP đặt lại mật khẩu:',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                validator: _validateEmail,
                decoration: const InputDecoration(
                  labelText: 'Email trường',
                  hintText: 'mssv@caothang.edu.vn',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorMessage!,
                  style: const TextStyle(color: AppColors.error, fontSize: 13),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isLoading ? null : () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: _isLoading ? null : _handleSendOtp,
            child: _isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : const Text('Gửi mã OTP'),
          ),
        ],
      );
    }

    // Step 2: Xác thực mã OTP
    if (_step == 2) {
      return AlertDialog(
        title: const Text('Xác thực mã OTP', style: TextStyle(fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Form(
              key: _formKeyStep2,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Mã OTP 6 số đã được gửi tới:\n${_emailController.text}',
                    style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _otpController,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 24, letterSpacing: 8, fontWeight: FontWeight.bold),
                    validator: (v) {
                      if (v == null || v.trim().length != 6) {
                        return 'Vui lòng nhập đủ 6 chữ số OTP';
                      }
                      return null;
                    },
                    decoration: const InputDecoration(
                      hintText: '------',
                      counterText: '',
                      prefixIcon: Icon(Icons.lock_clock_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: _countdown > 0
                        ? Text(
                            'Gửi lại mã sau ${_countdown}s',
                            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                          )
                        : TextButton(
                            onPressed: _isLoading ? null : _handleSendOtp,
                            child: const Text('Gửi lại mã OTP', style: TextStyle(fontSize: 12)),
                          ),
                  ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _errorMessage!,
                      style: const TextStyle(color: AppColors.error, fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isLoading
                ? null
                : () {
                    setState(() {
                      _step = 1;
                      _errorMessage = null;
                    });
                  },
            child: const Text('Quay lại'),
          ),
          ElevatedButton(
            onPressed: _isLoading ? null : _handleVerifyOtp,
            child: _isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : const Text('Xác nhận OTP'),
          ),
        ],
      );
    }

    // Step 3: Đặt lại mật khẩu mới (HOÀN TOÀN KHÔNG CÒN Ô NHẬP OTP)
    return AlertDialog(
      title: const Text('Đặt lại mật khẩu', style: TextStyle(fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Form(
            key: _formKeyStep3,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Tài khoản: ${_emailController.text}',
                  style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _newPasswordController,
                  obscureText: _obscureNewPassword,
                  validator: _validatePassword,
                  decoration: InputDecoration(
                    labelText: 'Mật khẩu mới (≥ 8 ký tự, chữ & số)',
                    hintText: 'Nhập mật khẩu mới',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(_obscureNewPassword ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _obscureNewPassword = !_obscureNewPassword),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _confirmPasswordController,
                  obscureText: _obscureConfirmPassword,
                  validator: (v) {
                    if (v == null || v.isEmpty) {
                      return 'Vui lòng xác nhận mật khẩu';
                    }
                    if (v != _newPasswordController.text) {
                      return 'Mật khẩu xác nhận không khớp';
                    }
                    return null;
                  },
                  decoration: InputDecoration(
                    labelText: 'Xác nhận mật khẩu mới',
                    hintText: 'Nhập lại mật khẩu mới',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(_obscureConfirmPassword ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
                    ),
                  ),
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _errorMessage!,
                    style: const TextStyle(color: AppColors.error, fontSize: 13),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading
              ? null
              : () {
                  setState(() {
                    _step = 2;
                    _errorMessage = null;
                  });
                },
          child: const Text('Quay lại'),
        ),
        ElevatedButton(
          onPressed: _isLoading ? null : _handleResetPassword,
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                )
              : const Text('Xác nhận đổi'),
        ),
      ],
    );
  }
}

class _OtpVerificationSheet extends ConsumerStatefulWidget {
  final String email;

  const _OtpVerificationSheet({required this.email});

  @override
  ConsumerState<_OtpVerificationSheet> createState() => _OtpVerificationSheetState();
}

class _OtpVerificationSheetState extends ConsumerState<_OtpVerificationSheet> {
  final _codeController = TextEditingController();
  int _countdown = 60;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  void _startCountdown() {
    setState(() => _countdown = 60);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdown > 0) {
        setState(() => _countdown--);
      } else {
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _verifyOtp() async {
    final code = _codeController.text.trim();
    if (code.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng nhập đủ 6 chữ số OTP')),
      );
      return;
    }

    final success = await ref.read(authNotifierProvider.notifier).verifyEmail(widget.email, code);
    if (success && mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Xác thực email thành công! Bạn có thể đăng nhập ngay.'),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Xác thực mã OTP',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.primary),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Mã OTP 6 số đã được gửi tới:\n${widget.email}',
            style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _codeController,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, letterSpacing: 8, fontWeight: FontWeight.bold),
            decoration: const InputDecoration(
              hintText: '------',
              counterText: '',
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _verifyOtp,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: AppColors.primary,
            ),
            child: const Text('Xác nhận OTP', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 12),
          Center(
            child: _countdown > 0
                ? Text(
                    'Gửi lại mã sau ${_countdown}s',
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                  )
                : TextButton(
                    onPressed: () async {
                      await ref.read(authNotifierProvider.notifier).resendOtp(widget.email);
                      _startCountdown();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Đã gửi lại mã OTP')),
                        );
                      }
                    },
                    child: const Text('Gửi lại mã OTP'),
                  ),
          ),
        ],
      ),
    );
  }
}
