import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/image_upload_picker.dart';
import '../../../auth/presentation/auth_notifier.dart';
import '../../../posts/presentation/screens/post_detail_screen.dart';

class CreateClaimScreen extends ConsumerStatefulWidget {
  final int postId;
  const CreateClaimScreen({super.key, required this.postId});

  @override
  ConsumerState<CreateClaimScreen> createState() => _CreateClaimScreenState();
}

class _CreateClaimScreenState extends ConsumerState<CreateClaimScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descController = TextEditingController();
  List<UploadedImageData> _images = [];
  bool _isUploadingImage = false;
  bool _committed = false;
  bool _submitting = false;

  @override
  void dispose() {
    _descController.dispose();
    super.dispose();
  }

  Future<void> _submitClaim() async {
    if (!_formKey.currentState!.validate() || !_committed) return;
    if (_isUploadingImage) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng đợi ảnh tải lên hoàn tất'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final evidenceImages = _images.asMap().entries.map((e) => {
        'url': e.value.url,
        'public_id': e.value.publicId,
        'sort_order': e.key,
      }).toList();

      await ref.read(dioClientProvider).dio.post(
        '/claims',
        data: {
          'post_id': widget.postId,
          'description': _descController.text.trim(),
          'evidence_images': evidenceImages,
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gửi yêu cầu nhận lại đồ thành công! Vui lòng chờ phản hồi.'),
            backgroundColor: AppColors.success,
          ),
        );
        context.pop(true);
      }
    } on DioException catch (e) {
      if (!mounted) return;
      String errorMsg = 'Lỗi gửi yêu cầu';
      final status = e.response?.statusCode;
      final serverMsg = e.response?.data?['error']?['message'] ?? e.response?.data?['detail'];

      if (status == 401) {
        errorMsg = 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMsg),
            backgroundColor: AppColors.error,
            action: SnackBarAction(
              label: 'Đăng nhập',
              textColor: Colors.white,
              onPressed: () => context.push('/auth'),
            ),
          ),
        );
        return;
      } else if (status == 409) {
        errorMsg = 'Bạn đã gửi yêu cầu nhận lại món đồ này rồi. Vui lòng chờ phản hồi từ nhà trường.';
      } else if (serverMsg != null && serverMsg.toString().isNotEmpty) {
        errorMsg = serverMsg.toString();
      } else {
        errorMsg = 'Lỗi máy chủ (${status ?? 'kết nối'}). Vui lòng thử lại sau.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMsg), backgroundColor: AppColors.error),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi: $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final user = authState.user;

    if (!authState.isAuthenticated || user == null) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          title: const Text('Xác minh nhận đồ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          backgroundColor: Colors.white,
          foregroundColor: AppColors.primary,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.lock_person_outlined, size: 64, color: AppColors.primary),
                const SizedBox(height: 16),
                const Text('Yêu cầu đăng nhập', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                const SizedBox(height: 8),
                const Text(
                  'Vui lòng đăng nhập tài khoản sinh viên/cán bộ trường để gửi minh chứng nhận lại đồ vật.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => context.push('/auth'),
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                  child: const Text('Đăng nhập ngay', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (user.role == 'admin') {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          title: const Text('Xác minh nhận đồ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          backgroundColor: Colors.white,
          foregroundColor: AppColors.primary,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.admin_panel_settings_outlined, size: 64, color: Colors.orange),
                const SizedBox(height: 16),
                const Text('Không khả dụng cho Quản trị viên', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                const SizedBox(height: 8),
                const Text(
                  'Tài khoản Quản trị viên thực hiện đối chiếu và duyệt trao trả đồ tại Cổng quản trị, không cần gửi đơn nhận đồ.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => context.go('/home'),
                  child: const Text('Quay về trang chủ'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final postDetail = ref.watch(postDetailProvider(widget.postId)).value;
    if (postDetail != null && postDetail.hasClaimed) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          title: const Text('Xác minh nhận đồ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          backgroundColor: Colors.white,
          foregroundColor: AppColors.primary,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.check_circle_outline, size: 64, color: Color(0xFFD97706)),
                const SizedBox(height: 16),
                const Text(
                  'Bạn đã gửi yêu cầu cho tin này',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Yêu cầu nhận lại đồ của bạn đang được cán bộ nhà trường đối chiếu và xét duyệt. Vui lòng không gửi yêu cầu lặp lại.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary, height: 1.4),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => context.pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                  child: const Text('Quay lại chi tiết tin', style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Xác minh nhận đồ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.primary,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Mô tả đặc điểm nhận dạng bí mật *',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 6),
              const Text(
                'Nhập các chi tiết chỉ chủ nhân mới biết (mã PIN, hình nền máy tính, giấy tờ bên trong ví...) để Admin đối chiếu:',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descController,
                maxLines: 4,
                validator: (v) => v == null || v.trim().length < 5 ? 'Vui lòng mô tả chi tiết tối thiểu 5 ký tự' : null,
                decoration: InputDecoration(
                  hintText: 'Ví dụ: Bên trong ví có thẻ căn cước tên Nguyễn Văn A, số sê-ri thẻ SV đuôi 1001...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 20),
              const Row(
                children: [
                  Icon(Icons.photo_library_outlined, size: 18, color: AppColors.primary),
                  SizedBox(width: 6),
                  Text(
                    'Ảnh minh chứng sở hữu (tùy chọn)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Tải lên tối đa 4 ảnh (Thẻ SV, CCCD, hóa đơn mua hàng, ảnh chụp cùng món đồ...) để Admin dễ dàng xác minh hơn.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.35),
              ),
              const SizedBox(height: 10),
              ImageUploadPicker(
                key: ValueKey('claim_picker_${_images.length}_${_images.map((e) => e.url).join()}'),
                maxImages: 4,
                initialImages: _images,
                onImagesChanged: (images) {
                  if (mounted) setState(() => _images = images);
                },
                onUploadStateChanged: (uploading) {
                  if (mounted) setState(() => _isUploadingImage = uploading);
                },
              ),
              const SizedBox(height: 20),
              CheckboxListTile(
                value: _committed,
                onChanged: (val) => setState(() => _committed = val ?? false),
                title: const Text(
                  'Tôi cam kết đây là tài sản của mình và chịu trách nhiệm trước Nhà trường nếu khai báo gian dối.',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                ),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _committed && !_submitting && !_isUploadingImage ? _submitClaim : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _submitting || _isUploadingImage
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)),
                          if (_isUploadingImage) ...[
                            const SizedBox(width: 10),
                            const Text('Đang tải ảnh lên...', style: TextStyle(color: Colors.white, fontSize: 14)),
                          ],
                        ],
                      )
                    : const Text('Gửi yêu cầu nhận đồ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
