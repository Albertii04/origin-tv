#import <Foundation/Foundation.h>
#import <Security/Security.h>

static NSDictionary *query(void) {
    return @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
             (__bridge id)kSecAttrService: @"MPGC.TV.WARP",
             (__bridge id)kSecAttrAccount: @"device-v1"};
}
int warp_read(void *buf, int capacity) {
    @autoreleasepool {
        if (![NSUserDefaults.standardUserDefaults boolForKey:@"mpgc.warp.accepted"] &&
            ![NSUserDefaults.standardUserDefaults boolForKey:@"mpgc.warp"]) return -1;
        NSMutableDictionary *q = [NSMutableDictionary dictionaryWithDictionary:query()];
        q[(__bridge id)kSecReturnData] = @YES;
        CFTypeRef data = NULL;
        OSStatus result = SecItemCopyMatching((__bridge CFDictionaryRef)q, &data);
        if (result == errSecItemNotFound) return 0;
        if (result != errSecSuccess) return -1;
        CFIndex len = CFDataGetLength(data);
        if (len > 0 && len <= capacity) memcpy(buf, CFDataGetBytePtr(data), len);
        CFRelease(data);
        return len > 0 && len <= capacity ? (int)len : -1;
    }
}
int warp_save(void *bytes, int len) {
    @autoreleasepool {
        NSMutableDictionary *q = [NSMutableDictionary dictionaryWithDictionary:query()];
        q[(__bridge id)kSecValueData] = [NSData dataWithBytes:bytes length:len];
        q[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly;
        return SecItemAdd((__bridge CFDictionaryRef)q, NULL) == errSecSuccess;
    }
}
