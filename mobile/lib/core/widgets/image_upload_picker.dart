import 'dart:io';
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

  const ImageUploadPicker({
    super.key,
    this.maxImages = 4,
    this.initialImages = const [],
    required this.onImagesChanged,
  });

  @override
  ConsumerState<ImageUploadPicker> createState() => _ImageUploadPickerState();
}

class _ImageUploadPickerState extends ConsumerState<ImageUploadPicker> {
  final ImagePicker _picker = ImagePicker();
  late List<UploadedImageData> _uploadedImages;
  bool _isUploading = false;
  double _uploadProgress = 0.0;

  @override
  void initState() {
    super.initState();
    _uploadedImages = List.from(widget.initialImages);
  }

  Future<void> _pickAndUploadImage() async {
    if (_uploadedImages.length >= widget.maxImages) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tối đa ${widget.maxImages} hình ảnh')),
      );
      return;
    }

    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 80, // Nén ảnh chất lượng 80 (SPEC §10)
      );

      if (pickedFile == null) return;

      setState(() {
        _isUploading = true;
        _uploadProgress = 0.0;
      });

      final dio = ref.read(dioClientProvider).dio;
      final file = File(pickedFile.path);
      final fileName = pickedFile.name;

      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(
          file.path,
          filename: fileName,
        ),
      });

      final response = await dio.post(
        ApiEndpoints.uploadImage,
        data: formData,
        onSendProgress: (sent, total) {
          if (total > 0) {
            setState(() {
              _uploadProgress = sent / total;
            });
          }
        },
      );

      final data = response.data as Map<String, dynamic>;
      final newImage = UploadedImageData(
        url: data['secure_url'] as String,
        publicId: data['public_id'] as String,
      );

      setState(() {
        _uploadedImages.add(newImage);
        _isUploading = false;
      });

      widget.onImagesChanged(_uploadedImages);
    } catch (e) {
      setState(() => _isUploading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Tải ảnh thất bại: $e. Bạn có thể nhấn thử lại.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  void _removeImage(int index) {
    setState(() {
      _uploadedImages.removeAt(index);
    });
    widget.onImagesChanged(_uploadedImages);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Hình ảnh minh chứng / vật phẩm',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            Text(
              '${_uploadedImages.length}/${widget.maxImages}',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 100,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              // Nút Thêm ảnh
              if (_uploadedImages.length < widget.maxImages)
                InkWell(
                  onTap: _isUploading ? null : _pickAndUploadImage,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 100,
                    height: 100,
                    margin: const EdgeInsets.only(right: 10),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.grey.shade300, style: BorderStyle.solid),
                    ),
                    child: _isUploading
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: CircularProgressIndicator(
                                    value: _uploadProgress > 0 ? _uploadProgress : null,
                                    strokeWidth: 2.5,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${(_uploadProgress * 100).toInt()}%',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          )
                        : const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_a_photo_outlined, size: 28, color: AppColors.primary),
                              SizedBox(height: 4),
                              Text('Chọn ảnh', style: TextStyle(fontSize: 11, color: AppColors.primary)),
                            ],
                          ),
                  ),
                ),

              // Danh sách ảnh đã tải lên
              ..._uploadedImages.asMap().entries.map((entry) {
                final index = entry.key;
                final image = entry.value;

                return Container(
                  width: 100,
                  height: 100,
                  margin: const EdgeInsets.only(right: 10),
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.network(
                          image.url,
                          width: 100,
                          height: 100,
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
                        child: GestureDetector(
                          onTap: () => _removeImage(index),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: Colors.black54,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.close, size: 14, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }
}
