#pragma once
#include <Arduino.h>
#include <vector>

bool initStorage();
bool isPhotoFile(const String &name);
bool validatePfaFile(const char *path);
std::vector<String> listPhotos();
String nextPhotoFilename();
String nextMediaFilename(const char *ext);
String notePathForMedia(const String &mediaPath);
void removeMediaAndNote(const String &mediaPath);
String jsonEscape(const String &s);
