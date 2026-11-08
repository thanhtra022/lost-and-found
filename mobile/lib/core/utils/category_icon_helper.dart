import 'package:flutter/material.dart';

class CategoryIconOption {
  final String key;
  final String label;
  final IconData icon;

  const CategoryIconOption({
    required this.key,
    required this.label,
    required this.icon,
  });
}

class CategoryIconHelper {
  // Danh sách các icon phổ biến cho đồ vật học đường
  static const List<CategoryIconOption> options = [
    CategoryIconOption(key: 'smartphone', label: 'Điện thoại', icon: Icons.smartphone),
    CategoryIconOption(key: 'laptop_mac', label: 'Laptop', icon: Icons.laptop_mac),
    CategoryIconOption(key: 'account_balance_wallet', label: 'Ví tiền', icon: Icons.account_balance_wallet),
    CategoryIconOption(key: 'badge', label: 'Thẻ SV/Giấy tờ', icon: Icons.badge),
    CategoryIconOption(key: 'vpn_key', label: 'Chìa khóa', icon: Icons.vpn_key),
    CategoryIconOption(key: 'credit_card', label: 'Thẻ xe/ATM', icon: Icons.credit_card),
    CategoryIconOption(key: 'backpack', label: 'Balo/Túi xách', icon: Icons.backpack),
    CategoryIconOption(key: 'menu_book', label: 'Sách vở', icon: Icons.menu_book),
    CategoryIconOption(key: 'headphones', label: 'Tai nghe', icon: Icons.headphones),
    CategoryIconOption(key: 'watch', label: 'Đồng hồ', icon: Icons.watch),
    CategoryIconOption(key: 'edit', label: 'Bút/Hộp bút', icon: Icons.edit),
    CategoryIconOption(key: 'umbrella', label: 'Dù/Ô', icon: Icons.umbrella),
    CategoryIconOption(key: 'local_drink', label: 'Bình nước', icon: Icons.local_drink),
    CategoryIconOption(key: 'checkroom', label: 'Áo khoác', icon: Icons.checkroom),
    CategoryIconOption(key: 'sports_soccer', label: 'Thể thao', icon: Icons.sports_soccer),
    CategoryIconOption(key: 'mouse', label: 'Chuột/Phụ kiện', icon: Icons.mouse),
    CategoryIconOption(key: 'usb', label: 'USB/Ổ cứng', icon: Icons.usb),
    CategoryIconOption(key: 'folder', label: 'Tài liệu', icon: Icons.folder),
    CategoryIconOption(key: 'visibility', label: 'Mắt kính', icon: Icons.visibility),
    CategoryIconOption(key: 'category', label: 'Khác', icon: Icons.category),
  ];

  static final Map<String, IconData> _iconMap = {
    for (final opt in options) opt.key: opt.icon,
    // Các từ khóa tương đương (aliases)
    'laptop': Icons.laptop_mac,
    'phone': Icons.smartphone,
    'wallet': Icons.account_balance_wallet,
    'key': Icons.vpn_key,
    'book': Icons.menu_book,
    'card': Icons.credit_card,
    'bag': Icons.backpack,
  };

  static final Map<String, String> _labelMap = {
    for (final opt in options) opt.key: opt.label,
    'laptop': 'Laptop',
    'phone': 'Điện thoại',
    'wallet': 'Ví tiền',
    'key': 'Chìa khóa',
    'book': 'Sách vở',
    'card': 'Thẻ xe/ATM',
    'bag': 'Balo/Túi xách',
  };

  /// Lấy IconData từ icon key string, fallback về Icons.category
  static IconData getIcon(String? key, {bool outlined = false}) {
    if (key == null || key.isEmpty) {
      return outlined ? Icons.category_outlined : Icons.category;
    }
    final icon = _iconMap[key.trim().toLowerCase()];
    if (icon != null) return icon;
    return outlined ? Icons.category_outlined : Icons.category;
  }

  /// Lấy nhãn hiển thị của icon
  static String getLabel(String? key) {
    if (key == null || key.isEmpty) return 'Khác';
    return _labelMap[key.trim().toLowerCase()] ?? key;
  }
}

