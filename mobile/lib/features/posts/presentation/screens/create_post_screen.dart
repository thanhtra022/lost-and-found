import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/category_icon_helper.dart';
import '../../../../core/widgets/image_upload_picker.dart';
import '../../../auth/presentation/auth_notifier.dart';
import '../../domain/post_model.dart';
import '../posts_notifier.dart';
import 'post_detail_screen.dart';

enum _PostType { lost, found }

class CreatePostScreen extends ConsumerStatefulWidget {
  final PostModel? postToEdit;
  final int? editPostId;

  const CreatePostScreen({
    super.key,
    this.postToEdit,
    this.editPostId,
  });

  bool get isEditing => postToEdit != null || editPostId != null;

  @override
  ConsumerState<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends ConsumerState<CreatePostScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _phoneController = TextEditingController();
  final _secretDetailsController = TextEditingController();
  final _customCategoryController = TextEditingController();

  bool get _isOtherCategorySelected {
    final selected = _categories.where((c) => c.id == _categoryId).firstOrNull;
    return selected?.name.trim().toLowerCase() == 'khác';
  }

  List<CategoryModel> _categories = [];
  List<LocationModel> _locations = [];
  List<UploadedImageData> _images = [];
  _PostType _type = _PostType.lost;
  int? _categoryId;
  int? _locationId;
  DateTime _eventTime = DateTime.now();
  bool _isLoadingOptions = true;
  bool _isLoadingPost = false;
  bool _isSubmitting = false;
  bool _isUploadingImage = false;
  bool _hasInitializedPhone = false;
  String? _optionsError;

  @override
  void initState() {
    super.initState();
    if (widget.postToEdit != null) {
      _applyPostData(widget.postToEdit!);
    } else if (widget.editPostId != null) {
      _loadPostToEdit(widget.editPostId!);
    } else {
      final currentUser = ref.read(authNotifierProvider).user;
      if (currentUser?.phone != null && currentUser!.phone!.trim().isNotEmpty) {
        _phoneController.text = currentUser.phone!.trim();
        _hasInitializedPhone = true;
      }
    }
    _loadOptions();
  }

  void _applyPostData(PostModel post) {
    _titleController.text = post.title;
    final rawDesc = post.description;
    final match = RegExp(r'^\[Loại đồ:\s*(.+?)\]\n?').firstMatch(rawDesc);
    if (match != null) {
      _customCategoryController.text = match.group(1)?.trim() ?? '';
      _descriptionController.text = rawDesc.substring(match.end).trimLeft();
    } else {
      _descriptionController.text = rawDesc;
    }
    _phoneController.text = post.contactPhone ?? '';
    _secretDetailsController.text = post.secretDetails ?? '';
    _hasInitializedPhone = true;
    _type = post.isLost ? _PostType.lost : _PostType.found;
    _categoryId = post.category.id;
    _locationId = post.location.id;
    _eventTime = post.eventTime;
    _images = post.images
        .map((img) => UploadedImageData(url: img.url, publicId: img.publicId))
        .toList();
  }

  Future<void> _loadPostToEdit(int id) async {
    setState(() => _isLoadingPost = true);
    final res = await ref.read(postsRepositoryProvider).getPostDetail(id);
    if (!mounted) return;
    res.when(
      success: (post) {
        setState(() {
          _isLoadingPost = false;
          _applyPostData(post);
        });
      },
      failure: (err) {
        setState(() => _isLoadingPost = false);
        _showMessage('Không thể tải bài viết: ${err.message}');
      },
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _phoneController.dispose();
    _secretDetailsController.dispose();
    _customCategoryController.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    setState(() {
      _isLoadingOptions = true;
      _optionsError = null;
    });

    final repository = ref.read(postsRepositoryProvider);
    final categoryResult = await repository.getCategories();
    final locationResult = await repository.getLocations();
    String? errorMessage;

    categoryResult.when(
      success: (categories) => _categories = categories,
      failure: (error) => errorMessage = error.message,
    );
    locationResult.when(
      success: (locations) => _locations = locations,
      failure: (error) {
        errorMessage = errorMessage == null
            ? error.message
            : '$errorMessage\n${error.message}';
      },
    );

    if (!mounted) return;
    setState(() {
      _isLoadingOptions = false;
      _optionsError = errorMessage;
    });
  }

  Future<void> _selectDate() async {
    final now = DateTime.now();
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _eventTime.isAfter(now) ? now : _eventTime,
      firstDate: DateTime(2000),
      lastDate: now,
      helpText: 'Chọn ngày xảy ra sự việc',
    );
    if (selectedDate == null || !mounted) return;

    setState(() {
      _eventTime = DateTime(
        selectedDate.year,
        selectedDate.month,
        selectedDate.day,
        _eventTime.hour,
        _eventTime.minute,
      );
    });
  }

  Future<void> _selectTime() async {
    final selectedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_eventTime),
      helpText: 'Chọn giờ xảy ra sự việc',
    );
    if (selectedTime == null || !mounted) return;

    final selectedDateTime = DateTime(
      _eventTime.year,
      _eventTime.month,
      _eventTime.day,
      selectedTime.hour,
      selectedTime.minute,
    );

    final now = DateTime.now();

    if (selectedDateTime.isAfter(now)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể chọn giờ vượt quá thời gian hiện tại'),
        ),
      );
      return;
    }

    setState(() => _eventTime = selectedDateTime);
  }

  Future<void> _submit() async {
    if (_isSubmitting || _isUploadingImage) return;
    if (!_formKey.currentState!.validate()) return;

    if (_categoryId == null || _locationId == null) {
      _showMessage('Vui lòng chọn danh mục và vị trí trong trường.');
      return;
    }
    if (_type == _PostType.found && _images.isEmpty) {
      _showMessage(
          'Tin nhặt được đồ bắt buộc đính kèm ít nhất một ảnh minh chứng.');
      return;
    }
    if (_eventTime.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thời gian xảy ra sự việc không hợp lệ')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final isEditing = widget.isEditing;
    final postId = widget.postToEdit?.id ?? widget.editPostId;
    final imagePayload = _images.asMap().entries.map((entry) {
      return {
        'url': entry.value.url,
        'public_id': entry.value.publicId,
        'sort_order': entry.key,
      };
    }).toList();

    final customCat = _customCategoryController.text.trim();
    final rawDescription = _descriptionController.text.trim();
    final finalDescription =
        (_isOtherCategorySelected && customCat.isNotEmpty)
            ? '[Loại đồ: $customCat]\n$rawDescription'
            : rawDescription;

    if (isEditing && postId != null) {
      final result = await ref.read(postsRepositoryProvider).updatePost(
            id: postId,
            title: _titleController.text,
            description: finalDescription,
            categoryId: _categoryId!,
            locationId: _locationId!,
            eventTime: _eventTime,
            contactPhone: _phoneController.text,
            secretDetails: _type == _PostType.found
                ? _secretDetailsController.text.trim()
                : null,
            images: imagePayload,
          );

      if (!mounted) return;
      result.when(
        success: (updatedPost) {
          ref.invalidate(postDetailProvider(postId));
          ref.invalidate(myPostsProvider);
          _showEditSuccessDialog(updatedPost);
        },
        failure: (error) {
          setState(() => _isSubmitting = false);
          _showMessage(error.message);
        },
      );
    } else {
      final result = await ref.read(postsRepositoryProvider).createPost(
            type: _type == _PostType.lost ? 'lost' : 'found',
            title: _titleController.text,
            description: finalDescription,
            categoryId: _categoryId!,
            locationId: _locationId!,
            eventTime: _eventTime,
            contactPhone: _phoneController.text,
            secretDetails: _type == _PostType.found
                ? _secretDetailsController.text.trim()
                : null,
            images: imagePayload,
          );

      if (!mounted) return;
      result.when(
        success: (_) => _showSuccessDialog(),
        failure: (error) {
          setState(() => _isSubmitting = false);
          _showMessage(error.message);
        },
      );
    }
  }

  Future<void> _showEditSuccessDialog(PostModel updatedPost) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon:
            const Icon(Icons.check_circle, color: AppColors.success, size: 44),
        title: const Text('Cập nhật tin thành công'),
        content: const Text(
          'Bài viết đã được cập nhật thành công!\n\nNếu bài viết trước đó đã được duyệt, bài sẽ được chuyển về trạng thái "Chờ duyệt" để quản trị viên kiểm tra lại nội dung mới.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14),
        ),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              if (context.canPop()) {
                context.pop(true);
              } else {
                context.go('/post/${updatedPost.id}');
              }
            },
            child: const Text('Xem bài viết'),
          ),
        ],
      ),
    );
    if (mounted) setState(() => _isSubmitting = false);
  }

  Future<void> _showSuccessDialog() async {
    final isFound = _type == _PostType.found;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon:
            const Icon(Icons.check_circle, color: AppColors.success, size: 48),
        title: Text(
          isFound ? 'Gửi tin nhặt đồ thành công' : 'Đăng tin thành công',
          style: const TextStyle(fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isFound
                    ? 'Bài viết đã được gửi và đang chờ Admin duyệt.'
                    : 'Bài viết đã gửi và đang chờ Admin duyệt.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 14, color: AppColors.textSecondary),
              ),
              if (isFound) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.location_on,
                              color: AppColors.primary, size: 18),
                          SizedBox(width: 6),
                          Text(
                            'Lưu ý quan trọng:',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: AppColors.primary),
                          ),
                        ],
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Bạn hãy đem vật phẩm đến cho nhà trường (Phòng CTCT-HSSV) để kiểm chứng thì bài viết mới được duyệt nhé.',
                        style: TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: Color(0xFF1E3A8A)),
                      ),
                      SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(Icons.stars, color: Color(0xFFD97706), size: 16),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Hoàn tất trao trả sẽ được cộng +10 điểm uy tín!',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFB45309)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              context.go('/home');
            },
            child: const Text('Đã hiểu & Về Trang chủ'),
          ),
        ],
      ),
    );
    if (mounted) setState(() => _isSubmitting = false);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      title: Text(widget.isEditing ? 'Chỉnh sửa tin' : 'Đăng tin mới'),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final user = authState.user;

    if (!_hasInitializedPhone &&
        user?.phone != null &&
        user!.phone!.trim().isNotEmpty) {
      _phoneController.text = user.phone!.trim();
      _hasInitializedPhone = true;
    }

    if (!authState.isAuthenticated || user == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: _buildAppBar(),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.login_outlined,
                    size: 64, color: AppColors.primary),
                const SizedBox(height: 16),
                const Text('Yêu cầu đăng nhập',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                const SizedBox(height: 8),
                const Text(
                  'Vui lòng đăng nhập tài khoản Sinh viên để đăng tin báo mất hoặc nhặt được đồ.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => context.push('/auth'),
                  child: const Text('Đăng nhập ngay'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (user.role == 'admin') {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: _buildAppBar(),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.admin_panel_settings,
                    size: 64, color: Colors.orange),
                const SizedBox(height: 16),
                const Text('Không khả dụng cho Quản trị viên',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                const SizedBox(height: 8),
                const Text(
                  'Chỉ tài khoản Sinh viên mới có quyền đăng tin báo mất / nhặt đồ.\nQuản trị viên thực hiện duyệt tin tại Cổng quản trị.',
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

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _buildAppBar(),
      body: SafeArea(
        child: (_isLoadingOptions || _isLoadingPost)
            ? const Center(child: CircularProgressIndicator())
            : _optionsError != null
                ? _buildOptionsError()
                : Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        Expanded(
                          child: AbsorbPointer(
                            absorbing: _isSubmitting,
                            child: SingleChildScrollView(
                              padding:
                                  const EdgeInsets.fromLTRB(20, 12, 20, 24),
                              child: _buildForm(),
                            ),
                          ),
                        ),
                        _buildSubmitButton(),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _buildOptionsError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined,
                size: 44, color: AppColors.error),
            const SizedBox(height: 12),
            Text(_optionsError!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _loadOptions,
              icon: const Icon(Icons.refresh),
              label: const Text('Thử tải lại'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _FieldLabel('Loại tin đăng'),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<_PostType>(
            segments: const [
              ButtonSegment(
                value: _PostType.lost,
                icon: Icon(Icons.search),
                label: Text('Tôi bị mất đồ'),
              ),
              ButtonSegment(
                value: _PostType.found,
                icon: Icon(Icons.inventory_2_outlined),
                label: Text('Tôi nhặt được đồ'),
              ),
            ],
            selected: {_type},
            onSelectionChanged: widget.isEditing
                ? null
                : (selection) {
                    setState(() => _type = selection.first);
                  },
          ),
        ),
        if (_type == _PostType.found) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: AppColors.primary, size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Lưu ý: Bạn hãy đem vật phẩm đến cho nhà trường (Phòng CTCT-HSSV) kiểm chứng để bài viết được duyệt.',
                    style: TextStyle(
                        fontSize: 12.5, height: 1.35, color: Color(0xFF1E3A8A)),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 22),
        const _FieldLabel('Danh mục'),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          value: _categoryId,
          isExpanded: true,
          decoration: _inputDecoration('Chọn danh mục'),
          items: _categories
              .map((category) => DropdownMenuItem(
                    value: category.id,
                    child: Row(
                      children: [
                        Icon(CategoryIconHelper.getIcon(category.icon),
                            size: 18, color: AppColors.primary),
                        const SizedBox(width: 10),
                        Expanded(
                            child: Text(category.name,
                                overflow: TextOverflow.ellipsis)),
                      ],
                    ),
                  ))
              .toList(),
          validator: (value) => value == null ? 'Vui lòng chọn danh mục' : null,
          onChanged: (value) {
            setState(() {
              _categoryId = value;
              if (!_isOtherCategorySelected) {
                _customCategoryController.clear();
              }
            });
          },
        ),
        if (_isOtherCategorySelected) ...[
          const SizedBox(height: 12),
          TextFormField(
            controller: _customCategoryController,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 50,
            decoration: _inputDecoration(
              'Nhập tên loại đồ vật (VD: Mắt kính, Dù, Áo khoác...)',
            ),
            validator: (value) {
              if (_isOtherCategorySelected &&
                  (value == null || value.trim().isEmpty)) {
                return 'Vui lòng nhập tên loại đồ vật';
              }
              return null;
            },
          ),
        ],
        const SizedBox(height: 18),
        const _FieldLabel('Vị trí trong trường'),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          value: _locationId,
          isExpanded: true,
          decoration: _inputDecoration('Chọn tòa nhà hoặc khu vực'),
          items: _locations
              .map((location) => DropdownMenuItem(
                    value: location.id,
                    child: Text(location.name, overflow: TextOverflow.ellipsis),
                  ))
              .toList(),
          validator: (value) => value == null ? 'Vui lòng chọn vị trí' : null,
          onChanged: (value) => setState(() => _locationId = value),
        ),
        
        const SizedBox(height: 18),
        const _FieldLabel('Thời gian xảy ra sự việc'),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _DateTimeButton(
                icon: Icons.calendar_month_outlined,
                value: '${_eventTime.day.toString().padLeft(2, '0')}/'
                    '${_eventTime.month.toString().padLeft(2, '0')}/'
                    '${_eventTime.year}',
                onTap: _selectDate,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _DateTimeButton(
                icon: Icons.schedule_outlined,
                value: '${_eventTime.hour.toString().padLeft(2, '0')}:'
                    '${_eventTime.minute.toString().padLeft(2, '0')}',
                onTap: _selectTime,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        const _FieldLabel('Tiêu đề'),
        const SizedBox(height: 8),
        TextFormField(
          controller: _titleController,
          textCapitalization: TextCapitalization.sentences,
          maxLength: 150,
          decoration: _inputDecoration(
            _type == _PostType.lost
                ? 'Ví dụ: Mất ví màu đen'
                : 'Ví dụ: Nhặt được ví màu đen',
          ),
          validator: (value) {
            final title = value?.trim() ?? '';
            if (title.length < 6) return 'Tiêu đề phải có ít nhất 6 ký tự';
            return null;
          },
        ),
        const SizedBox(height: 8),
        const _FieldLabel('Mô tả chi tiết'),
        const SizedBox(height: 8),
        TextFormField(
          controller: _descriptionController,
          textCapitalization: TextCapitalization.sentences,
          minLines: 4,
          maxLines: 7,
          decoration: _inputDecoration(
            'Mô tả đặc điểm, màu sắc và thông tin giúp nhận diện...',
          ),
          validator: (value) {
            if ((value?.trim().length ?? 0) < 10) {
              return 'Mô tả phải có ít nhất 10 ký tự';
            }
            return null;
          },
        ),
        if (_type == _PostType.found) ...[
          const SizedBox(height: 18),
          const Row(
            children: [
              Icon(Icons.lock_outline, size: 18, color: Color(0xFFD97706)),
              SizedBox(width: 6),
              Expanded(
                child: _FieldLabel('Đặc điểm bí mật (Chỉ người đăng và Admin thấy)'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Nhập các chi tiết đặc biệt để Admin đối chiếu khi có người nhận đồ (VD: vật phẩm bên trong ví, số seri, hình nền khóa điện thoại, vết trầy đặc biệt...). Thông tin này hoàn toàn ẩn trên bảng tin công khai.',
            style: TextStyle(
                fontSize: 12, color: AppColors.textSecondary, height: 1.35),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _secretDetailsController,
            textCapitalization: TextCapitalization.sentences,
            minLines: 2,
            maxLines: 4,
            decoration: _inputDecoration(
              'Ví dụ: Bên trong ngăn khóa kéo có 1 tờ 2 USD may mắn...',
            ),
          ),
        ],
        const SizedBox(height: 18),
        const _FieldLabel('Số điện thoại liên hệ (không bắt buộc)'),
        const SizedBox(height: 8),
        TextFormField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          maxLength: 20,
          decoration: _inputDecoration('Số điện thoại'),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: _FieldLabel(
                _type == _PostType.found
                    ? 'Ảnh minh chứng (bắt buộc)'
                    : 'Ảnh minh chứng (tùy chọn)',
              ),
            ),
            Text(
              _type == _PostType.found
                  ? '${_images.length}/4 · Bắt buộc ít nhất 1 ảnh'
                  : '${_images.length}/4 · Tùy chọn',
              style: TextStyle(
                color: _type == _PostType.found && _images.isEmpty
                    ? const Color(0xFFD97706)
                    : AppColors.textSecondary,
                fontSize: 12,
                fontWeight: _type == _PostType.found
                    ? FontWeight.w500
                    : FontWeight.normal,
              ),
            ),
          ],
        ),
        if (_type == _PostType.lost) ...[
          const SizedBox(height: 4),
          const Text(
            'Nếu không có ảnh thực tế, bạn có thể tải ảnh mẫu sản phẩm cùng loại trên mạng hoặc để trống (hệ thống sẽ tự gán biểu tượng theo danh mục).',
            style: TextStyle(
                fontSize: 12, color: AppColors.textSecondary, height: 1.3),
          ),
        ],
        const SizedBox(height: 10),
        ImageUploadPicker(
          key: ValueKey(
              'picker_${_images.length}_${_images.map((e) => e.url).join()}'),
          maxImages: 4,
          initialImages: _images,
          onImagesChanged: (images) {
            if (mounted) setState(() => _images = images);
          },
          onUploadStateChanged: (uploading) {
            if (mounted) setState(() => _isUploadingImage = uploading);
          },
        ),
      ],
    );
  }

  Widget _buildSubmitButton() {
    final canSubmit = !_isSubmitting && !_isUploadingImage;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: ElevatedButton(
        onPressed: canSubmit ? _submit : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
        child: _isSubmitting
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : Text(_isUploadingImage
                ? 'Đang tải ảnh...'
                : (widget.isEditing ? 'Lưu thay đổi' : 'Đăng tin')),
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;

  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.textPrimary,
        fontWeight: FontWeight.bold,
      ),
    );
  }
}

class _DateTimeButton extends StatelessWidget {
  final IconData icon;
  final String value;
  final VoidCallback onTap;

  const _DateTimeButton({
    required this.icon,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppColors.primary, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
