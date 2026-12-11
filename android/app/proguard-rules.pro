# flutter_local_notifications 用 Gson 把已排程通知序列化到
# SharedPreferences，并在闹钟到点、取消、再次排程时读回。
# release 构建的 R8 混淆如果剥掉 TypeToken 的泛型签名，运行时会抛
# “Missing type parameter”，表现为第一次排程成功、之后测试提醒/
# 取消/再排程全部失败，到点 receiver 加载通知时还可能崩溃。
# 因此保留插件与 Gson 的类、成员和泛型元数据；混淆本身不关闭。
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class com.google.gson.** { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keepattributes Signature
-keepattributes *Annotation*
-keepattributes EnclosingMethod
-keepattributes InnerClasses
-dontwarn sun.misc.Unsafe
