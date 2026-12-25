#pragma once
#include <Arduino.h>
#include <vector>

struct PhotoMeta {
  String name;
  size_t size;
};

struct AlbumEntry {
  String id;
  String name;
  std::vector<String> photos;
  uint16_t slideSec;
  bool random;
};

bool initStorage();
bool isPhotoFile(const String &name);
bool validatePfaFile(const char *path);
std::vector<String> listPhotos();
std::vector<PhotoMeta> listPhotosWithSize();
String nextPhotoFilename();
String nextMediaFilename(const char *ext);
String notePathForMedia(const String &mediaPath);
void removeMediaAndNote(const String &mediaPath);
size_t getFreeStorageBytes();
bool ensureFreeSpaceFifo(size_t requiredBytes);
String jsonEscape(const String &s);

bool loadAlbums(std::vector<AlbumEntry> &outAlbums, String &outStoredActiveId);
String serializeAlbumsJson(const String &curActiveId, const std::vector<AlbumEntry> &albums);
bool writeAlbumsAtomic(const String &canonicalJson);
bool parseAlbumsJson(const String &raw, std::vector<AlbumEntry> &outAlbums, bool &outHasActiveId, String &outActiveId);
std::vector<String> getAlbumPhotosById(const String &albumId, bool *outFound = nullptr);
std::vector<String> getSlideshowPhotoPool();
bool prunePhotoFromAlbums(const String &photoPath);
