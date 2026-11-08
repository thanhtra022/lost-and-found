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
      if (next.requiresOtp && next.pendingEmail != null) {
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
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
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
              const SizedBox(height: 28),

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
              const SizedBox(height: 24),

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
            onPressed: state.isLoading ? null : _handleLogin,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: AppColors.primary,
            ),
            child: state.isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                  )
                : const Text(
                    'Đăng nhập',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
    final emailCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quên mật khẩu'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Nhập email trường Cao Thắng để nhận mã OTP đặt lại mật khẩu:',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: emailCtrl,
              decoration: const InputDecoration(
                labelText: 'Email trường',
                hintText: 'mssv@caothang.edu.vn',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () async {
              final email = emailCtrl.text.trim();
              if (email.isNotEmpty) {
                await ref.read(authRepositoryProvider).forgotPassword(email: email);
                if (mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Nếu email hợp lệ, mã OTP đã được gửi')),
                  );
                }
              }
            },
            child: const Text('Gửi mã OTP'),
          ),
        ],
      ),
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
