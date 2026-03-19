# 컴시간 시간표 조회기

이 작업 폴더에는 `comci.net` 학생 시간표 조회 흐름을 다루는 PowerShell 스크립트가 포함되어 있습니다.

## 기본 학교

스크립트의 기본값은 다음과 같습니다.

- 학교: `한국디지털미디어고`
- 지역 힌트: `안산`
- 학교 코드: `29175`

그래서 가장 짧게 쓸 수 있는 명령은 아래와 같습니다.

```powershell
.\comtime.ps1 timetable -Grade 1 -Class 3
```

## 사용법

학교 검색:

```powershell
.\comtime.ps1 search
.\comtime.ps1 search 안산
```

한 반 시간표 조회:

```powershell
.\comtime.ps1 timetable -Grade 1 -Class 3
.\comtime.ps1 timetable -SchoolCode 29175 -Grade 1 -Class 3
```

기본 학교를 명시적으로 다시 지정:

```powershell
.\comtime.ps1 timetable -School "한국디지털미디어고" -Grade 1 -Class 3
```

JSON 형식으로 출력:

```powershell
.\comtime.ps1 timetable -Grade 1 -Class 3 -Json
```

학교가 여러 주차 범위를 제공할 때 특정 주차를 직접 선택:

```powershell
.\comtime.ps1 timetable -Grade 1 -Class 3 -Week 2
```

## 참고할거(?)

- 현재 공개 진입 사이트는 `https`가 아니라 `http`로 응답합니다.
- 학교 검색어는 `EUC-KR`로 인코딩해야 합니다.
- 시간표 API 응답 본문은 `UTF-8`입니다.
- 셀 앞에 `*`가 붙으면 현재 시간표가 기본 시간표와 다르다는 뜻입니다.
- `-School`과 `-SchoolCode`를 둘 다 생략하면 자동으로 `한국디지털미디어고`를 사용합니다.
