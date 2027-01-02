# FullKit 지원 소스 최종 통합 — 2027-01-02

[English](ReleaseNotes.en.md) · [출시 범위 및 설치](ReleaseGuide.ko.md)

NuGet 버전과 구분되는 소스 릴리스입니다. 기존 NuGet 패키지는 재게시하지 않습니다.

- 독립 출시 7개 라이브러리를 게시 리비전에 고정합니다.
- 검증된 CrossUi 소유권 개선을 통합합니다. 최종 Dispose에서 Counter·LightBulb·Controls Event를 해제하고 직접 소유 Desktop Host가 정리합니다. View 일시 분리는 공유 VM 종료와 구분합니다.
- 공통 개별 어셈블리·Framework 공개 API·Source Generator 동작을 유지합니다.
- 기존 WPF 회귀 및 Ontology·Graph 수정을 반영합니다. 과거 실패 기록은 보존합니다.
- FullKit ci.yml 선별 OIDC 배포를 유지합니다. 소스 태그는 패키지 일괄 게시를 유발하지 않습니다. Secret·Gate·제외·패키지 버전 변경은 없습니다.
- Unity PoC는 제외합니다. 간헐 잔존·API 차이·런타임 Root·기본 GameActivity·ARM64 실기기는 미해결·보류입니다.
- 별도 HighPerformance 연구는 출시하지 않습니다.

가이드에 정확한 패키지 SHA·플랫폼·설치·업그레이드·롤백을 명시했습니다. 필수 통합 CI·Sonar는 정상 GitHub 검사에서 확인합니다. 전체 소스 재현에는 Submodule 재귀 체크아웃이 필요합니다.
