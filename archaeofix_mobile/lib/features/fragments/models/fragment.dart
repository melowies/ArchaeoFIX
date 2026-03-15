class Fragment {
  const Fragment({
    required this.id,
    required this.fragmentCode,
    required this.title,
    required this.description,
    required this.material,
    required this.color,
    this.createdAt,
  });

  final String id;
  final String fragmentCode;
  final String title;
  final String description;
  final String material;
  final String color;
  final DateTime? createdAt;

  String get displayTitle => title.trim().isEmpty ? fragmentCode : title;

  factory Fragment.fromJson(Map<String, dynamic> json) {
    return Fragment(
      id: (json['id'] ?? '').toString(),
      fragmentCode: (json['fragment_code'] ?? json['fragmentCode'] ?? '')
          .toString(),
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      material: (json['material'] ?? '').toString(),
      color: (json['color'] ?? '').toString(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toCreatePayload() {
    return {
      'fragment_code': fragmentCode,
      'title': title,
      'description': description,
      'material': material,
      'color': color,
    };
  }
}
