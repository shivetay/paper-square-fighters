# WorkManagera wnosi SDK reklam. Bez tych reguł R8 psuje jego bazę i release pada przy starcie
# (googleads-mobile-flutter#1532).
-keep class * extends androidx.room.RoomDatabase
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
