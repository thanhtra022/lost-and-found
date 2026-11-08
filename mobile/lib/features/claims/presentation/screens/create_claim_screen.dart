import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/auth_notifier.dart';

class CreateClaimScreen extends ConsumerStatefulWidget {
  final int postId;
  const CreateClaimScreen({super.key, required this.postId});

  @override
  ConsumerState<CreateClaimScreen> createState() => _CreateClaimScreenState();
}

class _CreateClaimScreenState extends ConsumerState<CreateClaimScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descController = TextEditingController();
  bool _committed = false;
  bool _submitting = false;

  @override
  void dispose() {
    _descController.dispose();
    super.dispose();
  }

  Future<void> _submitClaim() async {
    if (!_formKey.currentState!.validate() || !_committed) return;

    setState(() => _submitting = true);
    try {
      await ref.read(dioClientProvider).dio.post(
        '/claims',
        data: {
          'post_id': widget.postId,
          'description': _descController.text.trim(),
          'evidence_images': [],
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gửi yêu cầu nhận lại đồ thành công! Vui lòng chờ phản hồi.'),
            backgroundColor: AppColors.success,
          ),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi gửi yêu cầu: $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Xác minh nhận đồ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.primary,
        elevation: 0,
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
                onPressed: _committed && !_submitting ? _submitClaim : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _submitting
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Gửi yêu cầu nhận đồ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
