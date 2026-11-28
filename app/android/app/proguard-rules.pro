# 릴리스 빌드 축소(R8) 보존 규칙.
#
# 광고 SDK가 끌고 오는 WorkManager는 Room으로 만든 데이터베이스(WorkDatabase_Impl)를
# 리플렉션으로 "기본 생성자"를 불러 만든다. 오래된 Room(2.2.5)의 규칙은 클래스만 지키고
# 생성자는 지키지 않아서, AGP 9의 R8(전체 모드)이 생성자를 지워 버리고 앱이 시작하자마자 죽었다
# (2026-11-27, "Failed to create an instance of androidx.work.impl.WorkDatabase").
-keep class * extends androidx.room.RoomDatabase { <init>(); }

# 같은 문제: WorkManager(2.7.0)의 규칙은 InputMerger 클래스만 지키고 생성자는 지키지 않는다.
# WorkManager는 작업을 실행할 때 InputMerger를 이름으로 찾아 기본 생성자로 만든다.
# 생성자가 지워지면 앱은 죽지 않지만 광고 SDK의 백그라운드 작업이 매번 실패한다.
-keep class * extends androidx.work.InputMerger { <init>(); }
