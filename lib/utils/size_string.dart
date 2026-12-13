extension SizeString on num {
  String get sizeString {
    final bytes = toDouble();
    if (bytes < 1024) {
      return '${bytes.round()} Bytes';
    }
    const units = ['KB', 'MB', 'GB'];
    var size = bytes;
    var unitIndex = -1;
    while (size >= 1024 && unitIndex < units.length - 1) {
      size /= 1024;
      unitIndex ++;
    }
    final rounded = (size * 10).round() / 10;
    return '$rounded ${units[unitIndex]}';
  }
}
