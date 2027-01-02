# Rebuilding repository evidence / 저장소 근거 자료 재생성

## Prerequisites / 준비 사항

Run in a **new recursive Windows checkout** at the revision under test. Use PowerShell 7.4+, .NET SDK 10.0.405 with .NET 8 and 9 runtimes, Python 3.13.3, Node 22 and Doxygen 1.17.0. Set `DOXYGEN_EXE` to its executable when it is outside PATH. The CI file pins the Windows archive and its SHA-256. Keep the Python environment outside the checkout.

대상 리비전의 하위 모듈을 모두 받은 새 Windows 복제본에서 실행합니다. 기존 웹 사이트, 기존 생성 디렉터리 및 로컬 문서 작성본과 분리합니다. 빌드한 다음에 근거 자료를 생성합니다. 개발 PC의 그래프나 HTML을 복사할 필요가 없습니다. CI의 도구 버전과 체크섬은 `.github/workflows/ci.yml`에서 확인합니다.

```powershell
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
git submodule status --recursive
$test = '20_SOURCES/200. Tests/Dreamine.FullKit.Tests/Dreamine.FullKit.Tests.csproj'
$envDir = Join-Path $env:TEMP ("dreamine-evidence-" + [guid]::NewGuid())
python -m venv $envDir
& "$envDir/Scripts/python.exe" -m pip install -r ./50_SETUP/Ontology/requirements.txt
dotnet build $test -c Release -m:1
./50_SETUP/UnderstandAnything/Build-RepositoryEvidence.ps1 -VirtualEnvironment $envDir
dotnet test $test -c Release --no-build --logger trx
```

Verify every submodule is at the recorded gitlink before starting. A leading minus, plus or U requires a fresh checkout or investigation. The script downloads a public viewer from the upstream release and verifies its SHA-256. Pass `-ViewerArchive <path>` to use an existing copy of that exact archive. Package installation still requires the relevant feeds.

## Data flow / 생성 순서

1. The pinned viewer and bilingual Doxygen XML and HTML populate a disposable output tree. Inspect per-project `build.log` and `warnings.log` for documentation diagnostics.
2. Roslyn syntax and project XML supply structural facts. Only literal project references are used in the domain graph. Dynamic MSBuild references and runtime calls are outside this scan. The two language enrichments share source identities.
3. The semantic audit, graph conversion, architecture checks, LinkML and SHACL validations must succeed before packing. Check the actual target counts, fixture results and unresolved declarations.
4. The dashboard contains project graphs and source mirrors. The tests also need the repository-side `.ua/ontology` reports and Doxygen index. Run the suite without a category filter.

PowerShell 스크립트가 검증한 뷰어와 영문·한글 문서를 준비합니다. 구문 트리와 프로젝트 XML에서 얻은 구조를 바탕으로 두 언어의 근거를 보강하고, 별도 소스 감사와 그래프 검증을 거칩니다. 구조 스캔은 동적 MSBuild 속성이나 런타임 호출을 추론하지 않습니다. 타깃 수, 양성·음성 대조군 및 미해결 선언을 확인합니다. 웹 대시보드만으로는 전체 테스트를 실행할 수 없습니다.

### Inferred links / 추론한 연결

Run `node --test 50_SETUP/UnderstandAnything/tests/Enrich-UnderstandGraph.Tests.mjs` to check both languages in temporary directories. The evidence build runs the same check. Cross-file links for nested types require identifiers for the containing types. A private member also needs evidence of its declaring type, including across partial declarations. Filtering a selected target keeps ambiguous calls unresolved. Comments, aliases and inheritance can still affect results. Use the source and project build to confirm a call.

임시 폴더에서 두 언어의 관계 추론을 확인합니다. 자료를 생성할 때도 같은 검사를 실행합니다. 다른 파일에서 중첩 형식을 참조하면 바깥 형식 이름까지 확인합니다. 분할 선언된 형식의 비공개 멤버를 연결하려면 해당 형식의 이름도 필요합니다. 후보가 여러 개면 연결을 확정하지 않습니다. 주석과 별칭, 상속의 영향이 남으므로 호출 여부는 원본 코드와 프로젝트 빌드로 확인합니다.

## Refresh and diagnosis / 갱신과 문제 해결

Use a fresh checkout after source or gitlink changes. Do not commit generated trees. Never point this script at a deployed site. Copy a validated artifact set as a unit when testing offline. The runtime reads a newer gzip file, or the gzip file alone, and validates the decompressed SHA-256 against the manifest. A newer or equally dated raw JSON takes precedence. Load metrics count the bytes of the selected representation plus the other repository inputs. Raw and gzip sizes are separately available in the manifest. An archive mismatch is a failed load. Rebuild the whole set after a failed validation.

소스나 하위 모듈이 바뀌면 새 복제본에서 다시 생성합니다. 검증 자료를 오프라인으로 이동할 때는 세트 전체를 함께 보존합니다. 더 최신인 압축본 또는 단독 압축본은 해제 후 매니페스트의 SHA-256과 대조합니다. 원본이 같거나 더 최신이면 원본을 사용합니다. 로드 크기는 실제 선택한 파일과 나머지 입력의 합계입니다. 해시 오류, 문서 누락, 오래된 그래프가 발생하면 생성 로그를 보존하고 새 복제본에서 전체 단계를 다시 실행합니다.
