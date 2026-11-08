import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../network/api_endpoints.dart';
import '../theme/app_colors.dart';
import '../../features/auth/presentation/auth_notifier.dart';

class UploadedImageData {
  final String url;
  final String publicId;

  const UploadedImageData({required this.url, required this.publicId});

  Map<String, dynamic> toJson() => {'url': url, 'public_id': publicId};
}

class ImageUploadPicker extends ConsumerStatefulWidget {
  final int maxImages;
  final List<UploadedImageData> initialImages;
  final ValueChanged<List<UploadedImageData>> onImagesChanged;
  final ValueChanged<bool>? onUploadStateChanged;
  final bool showHeader;
  final String? title;

  const ImageUploadPicker({
    super.key,
    this.maxImages = 4,
    this.initialImages = const [],
    required this.onImagesChanged,
    this.onUploadStateChanged,
    this.showHeader = false,
    this.title,
  });

  @override
  ConsumerState<ImageUploadPicker> createState() => _ImageUploadPickerState();
}

class _ImageUploadPickerState extends ConsumerState<ImageUploadPicker> {
  final ImagePicker _picker = ImagePicker();
  late List<UploadedImageData> _uploadedImages;
  XFile? _failedFile;
  String? _uploadError;
  bool _isUploading = false;
  double _uploadProgress = 0.0;

  @override
  void initState() {
    super.initState();
    _uploadedImages = List.from(widget.initialImages);
  }

  Future<void> _showImageSourcePicker() async {
    if (_uploadedImages.length >= widget.maxImages) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tối đa ${widget.maxImages} hình ảnh')),
      );
      return;
    }

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Chọn từ thư viện'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Chụp ảnh'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 80, // Nén ảnh chất lượng 80 (SPEC §10)
      );

      if (pickedFile != null) await _uploadFile(pickedFile);
    } catch (e) {
      _showUploadError('Không thể chọn ảnh: $e');
    }
  }

  Future<void> _retryUpload() async {
    final file = _failedFile;
    if (file != null) await _uploadFile(file);
  }

  Future<void> _uploadFile(XFile pickedFile) async {
    if (_isUploading || _uploadedImages.length >= widget.maxImages) return;
    setState(() {
      _isUploading = true;
      _uploadProgress = 0;
      _uploadError = null;
      _failedFile = null;
    });
    widget.onUploadStateChanged?.call(true);

    try {
      final dio = ref.read(dioClientProvider).dio;
      final bytes = await pickedFile.readAsBytes();
      final formData = FormData.fromMap({
        'file': MultipartFile.fromBytes(
          bytes,
          filename: pickedFile.name,
        ),
      });
      final response = await dio.post(
        ApiEndpoints.uploadImage,
        data: formData,
        onSendProgress: (sent, total) {
          if (mounted && total > 0) {
            setState(() => _uploadProgress = sent / total);
          }
        },
      );

      final data = response.data as Map<String, dynamic>;
      final url = data['secure_url'] as String?;
      final publicId = data['public_id'] as String?;
      if (url == null || publicId == null) {
        throw const FormatException('Máy chủ không trả về URL hoặc public_id của ảnh.');
      }

      if (!mounted) return;
      setState(() {
        _uploadedImages.add(UploadedImageData(url: url, publicId: publicId));
        _isUploading = false;
      });
      widget.onImagesChanged(List.unmodifiable(_uploadedImages));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isUploading = false;
        _failedFile = pickedFile;
        _uploadError = e.toString();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Tải ảnh thất bại: $e. Ảnh đã được giữ để thử lại.'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      widget.onUploadStateChanged?.call(false);
    }
  }

  void _showUploadError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.error),
    );
  }

  Future<void> _removeImage(int index) async {
    final image = _uploadedImages[index];
    try {
      await ref.read(dioClientProvider).dio.delete(
            ApiEndpoints.deleteImage(image.publicId),
          );
    } on DioException catch (e) {
      if (!mounted) return;
      final responseData = e.response?.data;
      final message = responseData is Map<String, dynamic>
          ? ((responseData['error'] as Map<String, dynamic>?)?['message'] as String?)
          : null;
      _showUploadError(message ?? 'Không thể xóa ảnh. Vui lòng thử lại.');
      return;
    }

    if (!mounted) return;
    setState(() {
      _uploadedImages.removeAt(index);
    });
    widget.onImagesChanged(List.unmodifiable(_uploadedImages));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showHeader) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                widget.title ?? 'Hình ảnh minh chứng / vật phẩm',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              Text(
                '${_uploadedImages.length}/${widget.maxImages}',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        if (_isUploading) ...[
          LinearProgressIndicator(
            value: _uploadProgress == 0 ? null : _uploadProgress,
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: Text('${(_uploadProgress * 100).toInt()}%'),
          ),
          const SizedBox(height: 8),
        ],
        if (_uploadError != null) ...[
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Tải ảnh thất bại. Nội dung form vẫn được giữ.',
                  style: TextStyle(color: AppColors.error, fontSize: 12),
                ),
              ),
              TextButton.icon(
                onPressed: _isUploading ? null : _retryUpload,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Thử tải lại'),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _uploadedImages.length +
              (_uploadedImages.length < widget.maxImages ? 1 : 0),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemBuilder: (context, index) {
            if (index == _uploadedImages.length) {
              return InkWell(
                onTap: _isUploading ? null : _showImageSourcePicker,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_a_photo_outlined, size: 28, color: AppColors.primary),
                      SizedBox(height: 4),
                      Text(
                        'Thêm ảnh',
                        style: TextStyle(fontSize: 12, color: AppColors.primary),
                      ),
                    ],
                  ),
                ),
              );
            }

            final image = _uploadedImages[index];
            return Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    image.url,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      color: Colors.grey.shade200,
                      child: const Icon(Icons.broken_image, color: Colors.grey),
                    ),
                  ),
                ),
                Positioned(
                  top: 4,
                  right: 4,
                  child: Material(
                    color: Colors.black54,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _isUploading ? null : () => _removeImage(index),
                      child: const Padding(
                        padding: EdgeInsets.all(5),
                        child: Icon(Icons.close, size: 16, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
