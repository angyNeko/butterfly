# Flutter Wrapper
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# Keep Android manifest components & AppWidget providers
-keep class com.angyorg.butterfly.MainActivity { *; }
-keep class com.angyorg.butterfly.ShareReceiverActivity { *; }
-keep class com.angyorg.butterfly.TransactionNotificationListener { *; }
-keep class com.angyorg.butterfly.BackgroundKeepAliveService { *; }
-keep class com.angyorg.butterfly.BootKeepAliveReceiver { *; }
-keep class com.angyorg.butterfly.DailySpendingWidgetProvider { *; }
-keep class com.angyorg.butterfly.WalletsWidgetProvider { *; }
-keep class com.angyorg.butterfly.DailySpendMiniWidgetProvider { *; }
-keep class com.angyorg.butterfly.AiCoreBridge { *; }

# Keep Kotlin metadata & coroutines safety
-keepattributes RuntimeVisibleAnnotations,AnnotationDefault,Signature,InnerClasses,EnclosingMethod
-dontwarn javax.annotation.**
