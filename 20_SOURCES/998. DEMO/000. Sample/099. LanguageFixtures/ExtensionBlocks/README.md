# Extension-block scanner fixture / 확장 구문 검사 자료

Parser-only C# 14 source for the existing generated-ontology regression. This folder is outside all project directories and is not compiled into an application or test assembly. The real repository scan must retain the named class and method without inventing an anonymous type for the extension block. It contains no Unity adapter or runtime compatibility implementation.

기존 Ontology 회귀 검사가 실제 저장소 스캔을 통해 읽는 C# 14 구문 자료입니다. 모든 csproj 밖에 있어 제품·테스트 어셈블리에 컴파일되지 않습니다. 클래스·메서드 검색 및 익명 타입 방지 조건을 유지하며 Unity 또는 런타임 호환 기능을 구현하지 않습니다. Unity 제외 뒤에도 이 회귀가 독립적으로 재현되도록 테스트 입력만 분리했습니다.

The language-fixture sample path uses the existing Method taxonomy. Functions below 200. Tests are TestCase by existing policy. That policy and the regression assertions are unchanged.

일반 메서드 분류를 검증하는 언어 자료이므로 샘플 영역에 둡니다. Tests 함수를 TestCase로 분류하는 기존 정책과 회귀 조건은 변경하지 않습니다.
