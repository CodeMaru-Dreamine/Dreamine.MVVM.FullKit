# Verified single-package releases

The [CI workflow](../workflows/ci.yml) keeps pull requests, main and v-prefixed tags as build and test triggers. A tag cannot publish. Use the **CI** workflow on **main** for both manual operations. The NuGet.org trusted publisher, workflow name and owner stay unchanged.

1. Review [packages.json](packages.json). It fixes the exact ID, stable version, previous public version, target family, coverage floor and dependency versions. Change it through a reviewed pull request when starting a new release cycle. For sibling project references, commit exact SHAs in the library's `.github/dependencies.json`.
2. Confirm the library PR, merge, main CI, required reviews, source and API compatibility, package owners, regression tests, Sonar quality gate, ratings, new findings and dependency releases. Run **prepare** with the package, version and full library main merge SHA. Leave all other fields empty. Its build runs without OIDC. Each SDK consumes a fresh local package with an isolated cache. The analyzer carries its portable symbols directly.
3. Download the resulting seven-day artifact, inspect its files and dependency graph, verify SHA-256 against the run summary, and run the applicable platform and private-data checks. Use **publish** only after the candidate is approved for release. Supply the exact same selection, preparation run ID, package SHA-256 and, unless this is the analyzer, symbol SHA-256. Both main revisions must still match.
4. Only the final job receives OIDC permission. It downloads that one artifact again by ID, verifies the digests and pushes the exact nupkg. The NuGet client also recognizes the adjacent snupkg. There is no wildcard, local API key or skip-duplicate path.
5. Wait for indexing. Test installation from NuGet.org in a fresh cache before preparing a dependent library. If a job stops after upload, check the package and symbol status first. Do not retry a version that has already been submitted. Correct released code with a new version. Do not replace existing versions or point main at an older publisher.

Run `pwsh -File .github/nuget/Test-Policy.ps1` to exercise the guard functions offline. This does not contact NuGet.org or issue an OIDC token.

## 한국어 운영 가이드

기존 PR, main, v 태그는 빌드와 테스트만 수행합니다. FullKit의 CI에서 main을 선택한 뒤 패키지 하나씩 진행합니다.

1. 배포 목록과 의존성 하한, 실제 소유자, 병합 SHA와 CI, 품질 게이트, 공개 API 및 관련 플랫폼 회귀를 확인합니다.
2. **prepare**로 해당 패키지와 버전, 병합 SHA를 지정합니다. 결과물의 파일, 소스 링크, 개인정보, 설치 결과 및 SHA-256을 대조합니다.
3. 모든 검사가 끝나면 **publish**에 같은 선택값과 준비 실행 ID, 패키지 및 심볼의 해시를 입력합니다. 분석기는 심볼이 내장되어 해당 칸을 비웁니다. 두 저장소의 main 중 하나라도 바뀌면 새로 검증합니다.
4. 업로드 후 인덱스와 심볼 반영 여부를 확인합니다. 실패나 지연 시 중복 게시하지 않습니다. 빈 캐시에서 공개 패키지를 재설치하고 실행한 다음 종속 패키지로 진행합니다. 공개된 버전의 결함은 새 버전으로 정정합니다.
