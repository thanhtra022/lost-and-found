import 'package:dio/dio.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/auth_notifier.dart';
import '../../../posts/presentation/posts_notifier.dart';
import '../../../posts/presentation/widgets/post_card.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _deptController;

  bool _isEditing = false;
  bool _isUploadingAvatar = false;
  bool _isUpdating = false;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authNotifierProvider).user;
    _nameController = TextEditingController(text: user?.fullName ?? '');
    _phoneController = TextEditingController(text: user?.phone ?? '');
    _deptController = TextEditingController(text: user?.department ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _deptController.dispose();
    super.dispose();
  }

  String _postStatusLabel(String status) {
    switch (status) {
      case 'pending':
        return 'Chờ duyệt';
      case 'approved':
        return 'Đã duyệt';
      case 'handover_pending':
        return 'Chờ trao trả';
      case 'rejected':
        return 'Từ chối';
      case 'resolved':
        return 'Đã trao trả';
      case 'closed':
        return 'Đã đóng';
      case 'archived':
        return 'Đã lưu trữ';
      default:
        return status;
    }
  }

  Color _postStatusColor(String status) {
    switch (status) {
      case 'pending':
        return Colors.orange;
      case 'approved':
        return Colors.green;
      case 'handover_pending':
        return const Color(0xFFD97706);
      case 'rejected':
        return Colors.red;
      case 'resolved':
        return Colors.blue;
      case 'closed':
        return Colors.grey;
      case 'archived':
        return Colors.blueGrey;
      default:
        return Colors.blueGrey;
    }
  }

  Future<void> _pickAndUploadAvatar(ImageSource source) async {
    try {
      final pickedFile = await _picker.pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );

      if (pickedFile == null) return;

      setState(() => _isUploadingAvatar = true);

      final Uint8List bytes = await pickedFile.readAsBytes();
      final fileName = pickedFile.name;

      final avatarUrl = await ref.read(authNotifierProvider.notifier).uploadAndSetAvatar(
            imageBytes: bytes,
            fileName: fileName,
          );

      if (!mounted) return;
      setState(() => _isUploadingAvatar = false);

      if (avatarUrl != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Cập nhật ảnh đại diện thành công'),
            backgroundColor: AppColors.success,
          ),
        );
      } else {
        final err = ref.read(authNotifierProvider).errorMessage ?? 'Không thể tải ảnh đại diện lên';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err), backgroundColor: AppColors.error),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploadingAvatar = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi tải ảnh: $e'), backgroundColor: AppColors.error),
      );
    }
  }

  void _showAvatarPickerModal() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Chọn ảnh đại diện',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.photo_camera, color: AppColors.primary),
                title: const Text('Chụp ảnh từ Camera'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadAvatar(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library, color: AppColors.primary),
                title: const Text('Chọn từ Thư viện'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadAvatar(ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleSaveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isUpdating = true);

    final success = await ref.read(authNotifierProvider.notifier).updateProfile(
          fullName: _nameController.text.trim(),
          phone: _phoneController.text.trim(),
          department: _deptController.text.trim(),
        );

    if (!mounted) return;
    setState(() {
      _isUpdating = false;
      if (success) _isEditing = false;
    });

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cập nhật hồ sơ thành công'),
          backgroundColor: AppColors.success,
        ),
      );
    } else {
      final err = ref.read(authNotifierProvider).errorMessage ?? 'Cập nhật thất bại';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: AppColors.error),
      );
    }
  }

  void _showChangePasswordDialog() {
    final oldPasswordCtrl = TextEditingController();
    final newPasswordCtrl = TextEditingController();
    final confirmPasswordCtrl = TextEditingController();
    final dialogFormKey = GlobalKey<FormState>();
    bool obscureOld = true;
    bool obscureNew = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Đổi mật khẩu', style: TextStyle(fontWeight: FontWeight.bold)),
          content: Form(
            key: dialogFormKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: oldPasswordCtrl,
                    obscureText: obscureOld,
                    decoration: InputDecoration(
                      labelText: 'Mật khẩu hiện tại',
                      suffixIcon: IconButton(
                        icon: Icon(obscureOld ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setDialogState(() => obscureOld = !obscureOld),
                      ),
                    ),
                    validator: (v) => v == null || v.isEmpty ? 'Vui lòng nhập mật khẩu cũ' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: newPasswordCtrl,
                    obscureText: obscureNew,
                    decoration: InputDecoration(
                      labelText: 'Mật khẩu mới',
                      suffixIcon: IconButton(
                        icon: Icon(obscureNew ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setDialogState(() => obscureNew = !obscureNew),
                      ),
                    ),
                    validator: (v) {
                      if (v == null || v.length < 8) return 'Tối thiểu 8 ký tự';
                      if (!RegExp(r'[A-Za-z]').hasMatch(v) || !RegExp(r'\d').hasMatch(v)) {
                        return 'Phải chứa cả chữ và số';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: confirmPasswordCtrl,
                    obscureText: obscureNew,
                    decoration: const InputDecoration(labelText: 'Xác nhận mật khẩu mới'),
                    validator: (v) => v != newPasswordCtrl.text ? 'Mật khẩu không khớp' : null,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: () async {
                if (!dialogFormKey.currentState!.validate()) return;
                final msg = await ref.read(authNotifierProvider.notifier).changePassword(
                      oldPassword: oldPasswordCtrl.text,
                      newPassword: newPasswordCtrl.text,
                    );
                if (mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(msg ?? 'Đổi mật khẩu thất bại'),
                      backgroundColor: msg != null ? AppColors.success : AppColors.error,
                    ),
                  );
                }
              },
              child: const Text('Xác nhận'),
            ),
          ],
        ),
      ),
    );
  }

  bool obscold(bool val) => !val;

  void _showLogoutConfirmDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đăng xuất'),
        content: const Text('Bạn có chắc chắn muốn đăng xuất khỏi tài khoản này?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(authNotifierProvider.notifier).logout();
              if (mounted) {
                context.go('/auth');
              }
            },
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authNotifierProvider).user;
    final isAdmin = user?.role == 'admin';

    final tabs = [
      const Tab(icon: Icon(Icons.person_outline), text: 'Thông tin'),
      if (!isAdmin) const Tab(icon: Icon(Icons.list_alt_outlined), text: 'Tin của bạn'),
      const Tab(icon: Icon(Icons.bookmark_outline), text: 'Tin đã lưu'),
      if (!isAdmin) const Tab(icon: Icon(Icons.assignment_outlined), text: 'Đơn nhận đồ'),
    ];

    final tabViews = [
      _buildProfileInfoTab(user),
      if (!isAdmin) _buildMyPostsTab(),
      _buildMyBookmarksTab(),
      if (!isAdmin) _buildMyClaimsTab(),
    ];

    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          title: const Text(
            'Hồ sơ cá nhân',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          elevation: 0,
          backgroundColor: Colors.white,
          foregroundColor: AppColors.primary,
          actions: [
            IconButton(
              icon: const Icon(Icons.logout, color: AppColors.error),
              tooltip: 'Đăng xuất',
              onPressed: _showLogoutConfirmDialog,
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: AppColors.primary,
            unselectedLabelColor: const Color(0xFF64748B),
            indicatorColor: AppColors.primary,
            indicatorWeight: 3,
            labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            tabs: tabs,
          ),
        ),
        body: TabBarView(
          children: tabViews,
        ),
      ),
    );
  }

  Widget _buildProfileInfoTab(dynamic user) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Column(
        children: [
         
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    CircleAvatar(
                      radius: 50,
                      backgroundColor: const Color(0xFFE2E8F0),
                      child: ClipOval(
                        child: user?.avatarUrl != null && user!.avatarUrl!.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: user.avatarUrl!,
                                width: 100,
                                height: 100,
                                fit: BoxFit.cover,
                                placeholder: (context, url) => const CircularProgressIndicator(strokeWidth: 2),
                                errorWidget: (context, url, error) => const Icon(
                                  Icons.person,
                                  size: 50,
                                  color: Color(0xFF94A3B8),
                                ),
                              )
                            : const Icon(
                                Icons.person,
                                size: 50,
                                color: Color(0xFF94A3B8),
                              ),
                      ),
                    ),
                    if (_isUploadingAvatar)
                      Container(
                        width: 100,
                        height: 100,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.5),
                          shape: BoxShape.circle,
                        ),
                        child: const Center(
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
                        ),
                      ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: InkWell(
                        onTap: _isUploadingAvatar ? null : _showAvatarPickerModal,
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.camera_alt, color: Colors.white, size: 18),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  user?.fullName ?? 'Chưa cập nhật tên',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 4),
                Text(
                  user?.email ?? '',
                  style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: user?.role == 'admin'
                            ? AppColors.error.withValues(alpha: 0.1)
                            : AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        user?.role == 'admin' ? 'Quản trị viên' : 'Sinh viên / Cán bộ',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: user?.role == 'admin' ? AppColors.error : AppColors.primary,
                        ),
                      ),
                    ),
                    if (user != null && user.role != 'admin') ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.stars_rounded, color: Color(0xFFD97706), size: 15),
                            const SizedBox(width: 4),
                            Text(
                              '${user.reputationScore} điểm uy tín',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFB45309),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Thông tin cá nhân',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                      ),
                      TextButton.icon(
                        icon: Icon(_isEditing ? Icons.close : Icons.edit, size: 18),
                        label: Text(_isEditing ? 'Hủy' : 'Chỉnh sửa'),
                        onPressed: () {
                          setState(() {
                            if (_isEditing) {
                              _nameController.text = user?.fullName ?? '';
                              _phoneController.text = user?.phone ?? '';
                              _deptController.text = user?.department ?? '';
                            }
                            _isEditing = !_isEditing;
                          });
                        },
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  _buildEditableItem(
                    label: 'Họ và tên',
                    controller: _nameController,
                    enabled: _isEditing,
                    validator: (v) => v == null || v.trim().length < 2 ? 'Họ và tên tối thiểu 2 ký tự' : null,
                  ),
                  const SizedBox(height: 12),
                  _buildInfoItem(
                    label: 'Mã số SV / Cán bộ',
                    value: user?.userCode ?? 'Chưa cập nhật',
                    readOnlyAlways: true,
                  ),
                  const SizedBox(height: 12),
                  _buildEditableItem(
                    label: 'Số điện thoại',
                    controller: _phoneController,
                    enabled: _isEditing,
                    keyboardType: TextInputType.phone,
                  ),
                  const SizedBox(height: 12),
                  _buildEditableItem(
                    label: 'Khoa / Đơn vị',
                    controller: _deptController,
                    enabled: _isEditing,
                  ),
                  if (_isEditing) ...[
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _isUpdating ? null : _handleSaveProfile,
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          backgroundColor: AppColors.primary,
                        ),
                        child: _isUpdating
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                              )
                            : const Text('Lưu thay đổi', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                ListTile(
                  title: const Text('Đổi mật khẩu', style: TextStyle(fontWeight: FontWeight.w600)),
                  trailing: const Icon(Icons.chevron_right, color: AppColors.textSecondary),
                  onTap: _showChangePasswordDialog,
                ),
                if (user?.role == 'admin') ...[
                  const Divider(height: 1),
                  ListTile(
                    title: const Text(
                      'Quản trị',
                      style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.error),
                    ),
                    subtitle: const Text('Duyệt tin, đối chiếu trao trả & tài khoản', style: TextStyle(fontSize: 12)),
                    trailing: const Icon(Icons.chevron_right, color: AppColors.error),
                    onTap: () => context.push('/admin'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMyClaimsTab() {
    return FutureBuilder(
      future: ref.read(dioClientProvider).dio.get('/claims/my-claims'),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          final error = snapshot.error;
          final body = error is DioException ? error.response?.data : null;
          final errorData = body is Map ? body['error'] : null;
          final errorCode = errorData is Map ? errorData['code'] : null;
          final accountDisabled = errorCode == 'ACCOUNT_DISABLED';

          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    accountDisabled
                        ? 'Tài khoản đã bị khóa. Vui lòng liên hệ quản trị viên.'
                        : 'Không tải được danh sách đơn nhận đồ. Vui lòng thử lại.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  if (accountDisabled)
                    ElevatedButton(
                      onPressed: () async {
                        await ref.read(authNotifierProvider.notifier).logout();
                        if (!context.mounted) return;
                        context.go('/auth');
                      },
                      child: const Text('Về màn hình đăng nhập'),
                    )
                  else
                    ElevatedButton(
                      onPressed: () => setState(() {}),
                      child: const Text('Thử lại'),
                    ),
                ],
              ),
            ),
          );
        }
        final data = snapshot.data?.data as List<dynamic>? ?? [];
        if (data.isEmpty) {
          return RefreshIndicator(
            onRefresh: () async => setState(() {}),
            child: ListView(
              children: const [
                SizedBox(height: 120),
                Center(
                  child: Column(
                    children: [
                      Icon(Icons.assignment_late_outlined, size: 64, color: Color(0xFF94A3B8)),
                      SizedBox(height: 12),
                      Text(
                        'Bạn chưa gửi yêu cầu nhận lại món đồ nào',
                        style: TextStyle(fontSize: 16, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () async => setState(() {}),
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: data.length,
            itemBuilder: (context, index) {
              final claim = data[index];
              final post = claim['post'];
              final status = claim['status'] ?? 'pending';
              final handoverCode = claim['handover_code'];
              final adminNote = claim['admin_note'];
              final description = claim['description'] ?? '';

              String statusText;
              Color statusColor;
              switch (status) {
                case 'accepted':
                case 'approved':
                  statusText = 'Chờ nhận đồ';
                  statusColor = const Color(0xFFD97706);
                  break;
                case 'completed':
                  statusText = 'Đã nhận đồ';
                  statusColor = Colors.green;
                  break;
                case 'rejected':
                  statusText = 'Từ chối';
                  statusColor = Colors.red;
                  break;
                case 'cancelled':
                  statusText = 'Đã hủy';
                  statusColor = Colors.grey;
                  break;
                default:
                  statusText = 'Chờ đối chiếu';
                  statusColor = Colors.orange;
              }

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              post?['title'] ?? 'Bài đăng #${claim['post_id']}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                            ),
                            child: Text(
                              statusText,
                              style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Minh chứng: $description',
                        style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if ((status == 'accepted' || status == 'approved') && handoverCode != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.green.shade300),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.key, color: Colors.green, size: 18),
                              const SizedBox(width: 8),
                              Text(
                                'Mã nhận đồ: $handoverCode',
                                style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green, fontSize: 14),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (adminNote != null && adminNote.toString().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Phản hồi từ Admin: $adminNote',
                          style: TextStyle(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            color: status == 'rejected' ? Colors.red.shade700 : Colors.black87,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _handleReopenPost(int postId) async {
    final res = await ref.read(postsRepositoryProvider).reopenPost(postId);
    if (!mounted) return;
    res.when(
      success: (_) {
        ref.invalidate(myPostsProvider);
        ref.invalidate(postsNotifierProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã mở lại tin lên bảng tin công khai'), backgroundColor: Colors.green),
        );
      },
      failure: (err) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err.message), backgroundColor: Colors.red),
        );
      },
    );
  }

  Widget _buildMyPostsTab() {
    final postsAsync = ref.watch(myPostsProvider);

    return postsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Text('Không thể tải tin đã đăng: $error'),
      ),
      data: (result) => result.when(
        success: (posts) {
          if (posts.isEmpty) {
            return RefreshIndicator(
              onRefresh: () async => ref.refresh(myPostsProvider),
              child: ListView(
                children: const [
                  SizedBox(height: 120),
                  Center(
                    child: Column(
                      children: [
                        Icon(Icons.inbox_outlined, size: 64, color: Color(0xFF94A3B8)),
                        SizedBox(height: 12),
                        Text(
                          'Bạn chưa đăng tin nào',
                          style: TextStyle(fontSize: 16, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async => ref.refresh(myPostsProvider),
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              itemCount: posts.length,
              itemBuilder: (context, index) {
                final post = posts[index];

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 6),
                        child: Row(
                          children: [
                            Chip(
                              label: Text(
                                _postStatusLabel(post.status),
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                              backgroundColor: _postStatusColor(post.status),
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                            ),
                            if (post.status == 'archived' || post.status == 'closed') ...[
                              const SizedBox(width: 8),
                              TextButton.icon(
                                icon: const Icon(Icons.refresh, size: 16),
                                label: const Text('Mở lại tin', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.primary,
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () => _handleReopenPost(post.id),
                              ),
                            ],
                          ],
                        ),
                      ),
                      PostCard(
                        post: post,
                        onTap: () => context.push('/post/${post.id}'),
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
        failure: (error) => Center(
          child: Text('Không thể tải tin đã đăng: ${error.message}'),
        ),
      ),
    );
  }

  Widget _buildMyBookmarksTab() {
    final bookmarksAsync = ref.watch(myBookmarksProvider);

    return bookmarksAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Text('Không thể tải tin đã lưu: $error'),
      ),
      data: (result) => result.when(
        success: (posts) {
          if (posts.isEmpty) {
            return RefreshIndicator(
              onRefresh: () async => ref.refresh(myBookmarksProvider),
              child: ListView(
                children: const [
                  SizedBox(height: 120),
                  Center(
                    child: Column(
                      children: [
                        Icon(Icons.bookmark_outline, size: 64, color: Color(0xFF94A3B8)),
                        SizedBox(height: 12),
                        Text(
                          'Bạn chưa lưu tin nào',
                          style: TextStyle(fontSize: 16, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Hãy bấm vào biểu tượng bookmark trên tin để lưu lại xem sau',
                          style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async => ref.refresh(myBookmarksProvider),
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              itemCount: posts.length,
              itemBuilder: (context, index) {
                final post = posts[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: PostCard(
                    post: post,
                    onTap: () => context.push('/post/${post.id}'),
                  ),
                );
              },
            ),
          );
        },
        failure: (error) => Center(
          child: Text('Không thể tải tin đã lưu: ${error.message}'),
        ),
      ),
    );
  }

  Widget _buildInfoItem({
    required String label,
    required String value,
    bool readOnlyAlways = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF64748B))),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Text(
            value,
            style: const TextStyle(fontSize: 14, color: AppColors.textPrimary, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }

  Widget _buildEditableItem({
    required String label,
    required TextEditingController controller,
    required bool enabled,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF64748B))),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          enabled: enabled,
          keyboardType: keyboardType,
          validator: validator,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: enabled ? AppColors.textPrimary : const Color(0xFF64748B),
          ),
          decoration: InputDecoration(
            filled: !enabled,
            fillColor: const Color(0xFFF8FAFC),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
          ),
        ),
      ],
    );
  }
}