# Keep the small native notification boundary stable for release instrumentation.
# The Android service and Flutter method bridge use these journal/parser types.
-keep class com.vito.ifintract.BankNotification** { *; }
