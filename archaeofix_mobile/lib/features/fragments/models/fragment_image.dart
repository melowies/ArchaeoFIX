class FragmentImage {
  const FragmentImage({
    required this.id,
    required this.fragmentId,
    required this.imageUrl,
    required this.caption,
    this.uploadedAt,
  });

  final String id;
  final String fragmentId;
  final String imageUrl;
  final String caption;
  final DateTime? uploadedAt;

  factory FragmentImage.fromJson(Map<String, dynamic> json) {
    return FragmentImage(
      id: (json['id'] ?? '').toString(),
      fragmentId: (json['fragment'] ?? json['fragment_id'] ?? '').toString(),
        imageUrl: (json['file_path'] ?? json['image'] ?? json['image_url'] ?? '')
          .toString(),
      caption: (json['caption'] ?? '').toString(),
      uploadedAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }
}
