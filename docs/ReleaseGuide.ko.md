# 출시 범위 및 설치·업그레이드·롤백

[English](ReleaseGuide.en.md) · [릴리스 노트](ReleaseNotes.ko.md)

## 출시 경계

이번 소스 통합은 이미 게시된 7개 라이브러리의 검증된 리비전을 고정합니다. 새 NuGet 버전은 게시하지 않습니다. Windows 중심 FullKit 메타 패키지는 1.0.9를 유지하며 Unity 패키지가 아닙니다. 기존 메타 패키지의 의존성을 소급 변경하지 않습니다.

| Package | Version | Released source commit |
|---|---|---|
|[Dreamine.MVVM.Interfaces](https://www.nuget.org/packages/Dreamine.MVVM.Interfaces/1.1.0)|1.1.0|[52a2503b0b38](https://github.com/CodeMaru-Dreamine/Dreamine.MVVM.Interfaces/commit/52a2503b0b38fed961d824bcbabd3bb988d81f8c)|
|[Dreamine.MVVM.ViewModels](https://www.nuget.org/packages/Dreamine.MVVM.ViewModels/1.1.0)|1.1.0|[de490a0494f1](https://github.com/CodeMaru-Dreamine/Dreamine.MVVM.ViewModels/commit/de490a0494f1c1e5de78b3bd8a0c67b1cf0978fd)|
|[Dreamine.MVVM.Generators](https://www.nuget.org/packages/Dreamine.MVVM.Generators/1.1.0)|1.1.0|[71ad51ec25b5](https://github.com/CodeMaru-Dreamine/Dreamine.MVVM.Generators/commit/71ad51ec25b53b80933bf536efb6905a42bce5e9)|
|[Dreamine.MVVM.Locators](https://www.nuget.org/packages/Dreamine.MVVM.Locators/1.1.0)|1.1.0|[1f42a7ba3269](https://github.com/CodeMaru-Dreamine/Dreamine.MVVM.Locators/commit/1f42a7ba3269bded1efeff7ca99b82028ef7d3fe)|
|[Dreamine.MVVM.Core](https://www.nuget.org/packages/Dreamine.MVVM.Core/1.1.0)|1.1.0|[69fe251f6dfd](https://github.com/CodeMaru-Dreamine/Dreamine.MVVM.Core/commit/69fe251f6dfd5d80e432f50c3fe6f7afa5ce7361)|
|[Dreamine.Hybrid.Wpf](https://www.nuget.org/packages/Dreamine.Hybrid.Wpf/1.0.4)|1.0.4|[6732a11fe90d](https://github.com/CodeMaru-Dreamine/Dreamine.Hybrid.Wpf/commit/6732a11fe90d0e828b724c8a718764edf745ea72)|
|[Dreamine.UI.Wpf.Controls](https://www.nuget.org/packages/Dreamine.UI.Wpf.Controls/1.1.0)|1.1.0|[41664ba870f6](https://github.com/CodeMaru-Dreamine/Dreamine.UI.Wpf.Controls/commit/41664ba870f6da74575bec585953ab13af65188c)|

## 플랫폼 및 검증 범위

| 영역 | 출시 판정 | 검증 한계 |
|---|---|---|
| Interfaces·ViewModels·Locators·Core | 위 버전 정식 출시 | 개별 net8.0/netstandard2.1 어셈블리, .NET 8/9 소비자 및 안정 SDK 10 검증. 모든 런타임 인증을 뜻하지 않음 |
| Source Generator | 1.1.0 정식 출시 | 기존 생성기·출력 호환성 검증. 신규 생명주기 생성기 추가 없음 |
| WPF·Hybrid.Wpf·Controls | Windows 범위 출시 | Release 빌드·제품 코드 테스트·통합 회귀. 해당 런타임 및 필요한 WebView2 요구 |
| WinForms·Blazor | 기존 Adapter 유지 | CrossUi 소유권 및 기존 회귀·빌드 검증. 무관한 라이브러리 일괄 버전 변경 없음 |
| MAUI | 기존 Adapter 유지 | 기존 Release 빌드 및 17개 테스트. Android/iOS 실기기 앱 전체 검증 아님 |
| Unity uGUI·UI Toolkit | 정식 출시 보류 | PoC 제외. Mono/IL2CPP 간헐 잔존 및 내부 참조 경로는 원인 미확정 |
| Unity Android | 보류 | 기본 GameActivity 안정성 미해결, ARM64 실기기 미검증. 에뮬레이터 번역 실행과 실기기 검증 구분 |

기존 대표 집계는 897건 성공(FullKit 558·개별 라이브러리 303·MAUI 17·Unity 19)입니다. Unity는 과거 증거이며 정식 지원 승인이 아닙니다. 원격 CI 및 반복 Scene 검사를 중복 합산하지 않습니다. 최종 통합에는 기존 CI·Sonar Quality Gate 통과가 별도로 필요합니다.

기록된 FullKit Sonar는 신뢰성·보안·유지보수성 A, 커버리지 85.8%입니다. 별도 제품 DLL 계측은 Hybrid.Wpf 339/371줄(91.37%), Controls 3111/3447줄(90.25%)로 범위가 다릅니다. 분석 제외 및 Gate 기준은 변경하지 않았습니다.

## 설치

필요한 개별 패키지를 고정합니다. WPF FullKit 묶음을 Unity·비 Windows 타깃에 설치하지 않습니다.

    dotnet add YourApp.csproj package Dreamine.MVVM.Core --version 1.1.0
    dotnet add YourApp.csproj package Dreamine.MVVM.Generators --version 1.1.0

필요한 Windows WPF 앱에만 다음을 적용합니다.

    dotnet add YourApp.csproj package Dreamine.Hybrid.Wpf --version 1.0.4
    dotnet add YourApp.csproj package Dreamine.UI.Wpf.Controls --version 1.1.0
    dotnet restore YourApp.csproj

생성기는 기존 Analyzer 참조 패턴을 유지하며 런타임 플러그인 폴더에 복사하지 않습니다. 공통 의존성은 검증된 조합을 사용합니다. 동일 타입을 포함한 실험용 단일 Bridge DLL과 개별 DLL을 혼용하지 않습니다.

소스는 재귀 Clone 후 GitHub Releases의 소스 릴리스 태그를 선택합니다. 고정 gitlink를 유지하며 submodule remote 일괄 갱신을 하지 않습니다.

    git clone --recursive https://github.com/CodeMaru-Dreamine/Dreamine.MVVM.FullKit.git
    cd Dreamine.MVVM.FullKit
    git switch --detach <source-release-tag>
    git submodule update --init --recursive

GitHub 자동 소스 압축 파일은 Submodule 본문을 포함하지 않습니다. 재귀 체크아웃을 사용합니다. CI 안정 SDK는 8.0.428·9.0.315·10.0.405이며 Preview는 필요하지 않습니다. Ontology·문서 생성 선행 도구 및 회귀 명령은 기존 CI를 따릅니다.

## 업그레이드 및 롤백

1. 앱의 기존 Commit·패키지 참조·잠금 파일·배포 산출물을 보존합니다.
2. 위 버전을 고정하여 Restore·Build·앱 회귀 검사를 수행합니다. Dispatcher·Binding·DI 소유권 정책은 유지합니다.
3. CrossUi 세 ViewModel에 IDisposable이 추가되었습니다. 직접 소유자가 최종 종료 시 Dispose합니다. 일시 숨김·비활성화는 Binding만 분리합니다. 공유 VM·Service·Event를 빌려 쓰는 View는 임의 Dispose하지 않습니다. Framework DI Container 정책은 바꾸지 않았습니다.
4. 롤백은 보존한 앱 소스·패키지 버전으로 복구하여 Restore 후 기존 산출물로 배포합니다. 공개 패키지·태그는 삭제·덮어쓰기 하지 않습니다. 소스 롤백 시 당시 gitlink도 복원합니다.

## 제한 및 후속 연구

세 Sample ViewModel의 장수명 Event 구독은 Sample 소유권 결함으로 해제·Dispose 수정 및 검증을 완료했습니다. 별도 Unity 간헐 잔존의 원인이라는 증거는 없습니다. 최초 Mono 6개와 이후 Native 관찰은 구분합니다.

메모리 API 차이는 실패 기록으로 보존합니다. 비원자적 계측이 모든 차이를 입증하지 않습니다. 확보한 Profiler·Native 그래프만으로 Root를 확정하거나 Unity·Framework 결함으로 단정하지 않습니다. 강제 GC·WeakReference 우회 및 기준 완화는 출시 내용에 없습니다.

PoC·재현 코드·로그·덤프·스냅샷·생성 ID·실패 기록은 비공개 인계 자료에 보존합니다. 제품 바이너리로 포함하지 않습니다. 추가 패치 비교·Root 추적·반복 실험은 사용자 지시에 따라 종료했습니다. 별도 HighPerformance 연구는 미출시이며 제품 출시 집계에서 제외합니다.
