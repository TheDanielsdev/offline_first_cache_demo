// lib/models/post.dart
class Post {
  final int id;
  final int userId;
  final String title;
  final String body;
  final bool isOptimistic;

  const Post({
    required this.id,
    required this.userId,
    required this.title,
    required this.body,
    this.isOptimistic = false,
  });

  factory Post.fromJson(Map<String, dynamic> json) => Post(
        id: json['id'] as int? ?? 0,
        userId: json['userId'] as int? ?? 1,
        title: json['title'] as String? ?? '',
        body: json['body'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'title': title,
        'body': body,
      };

  Post copyWith({bool? isOptimistic}) => Post(
        id: id,
        userId: userId,
        title: title,
        body: body,
        isOptimistic: isOptimistic ?? this.isOptimistic,
      );
}
