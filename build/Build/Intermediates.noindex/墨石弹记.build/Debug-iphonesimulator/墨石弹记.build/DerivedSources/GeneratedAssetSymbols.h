#import <Foundation/Foundation.h>

#if __has_attribute(swift_private)
#define AC_SWIFT_PRIVATE __attribute__((swift_private))
#else
#define AC_SWIFT_PRIVATE
#endif

/// The resource bundle ID.
static NSString * const ACBundleID AC_SWIFT_PRIVATE = @"com.coursework.moshidanji.s1004246220";

/// The "AccentColor" asset catalog color resource.
static NSString * const ACColorNameAccentColor AC_SWIFT_PRIVATE = @"AccentColor";

/// The "bamboo" asset catalog image resource.
static NSString * const ACImageNameBamboo AC_SWIFT_PRIVATE = @"bamboo";

/// The "landscape" asset catalog image resource.
static NSString * const ACImageNameLandscape AC_SWIFT_PRIVATE = @"landscape";

#undef AC_SWIFT_PRIVATE
