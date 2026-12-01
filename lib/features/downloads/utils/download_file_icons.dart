/// Shared image-extension detection for download file-type icons.
const Set<String> imageFileExtensions = {
  'jpg',
  'jpeg',
  'png',
  'gif',
  'webp',
  'bmp',
  'heic',
  'heif',
  'svg',
  'avif',
  'tif',
  'tiff',
};

/// True for a full file name (`photo.jpg`) or a bare extension (`jpg`).
bool isImageFileName(String name) {
  final lower = name.toLowerCase();
  final dot = lower.lastIndexOf('.');
  final ext = dot >= 0 ? lower.substring(dot + 1) : lower;
  return imageFileExtensions.contains(ext);
}
