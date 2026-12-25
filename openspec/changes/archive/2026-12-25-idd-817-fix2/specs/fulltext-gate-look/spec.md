## MODIFIED Requirements

### Requirement: An Atypon showLogin path segment SHALL have the look of a login page

A URL SHALL have the look of a login page when one whole path segment, after percent-decoding (a segment whose escapes cannot be decoded is left as it is), lowercasing, removing any `;` path parameters and removing one web-page extension, equals `showlogin`. This list SHALL be used for path segments only: a host label `showlogin` SHALL NOT make a host a login host, and `showlogin` inside a longer hyphenated slug SHALL NOT count. The login words shared by host and path SHALL NOT gain `showlogin`. When the fetch command judges an HTML page on the article site at any point before navigating to the PDF link (the DOI landing page once it has settled; the page the tab has moved to by the time its text is read; the page judged again after waiting for the PDF link; the page the tab settles on when its URL is no longer that of the judged page, after the page's PDF link is looked for or right before navigating; or, when the command resumes on the article site before navigating, the tab once it answers as a settled web page) and that page's URL has this look, it SHALL pause the whole run (exit 6) with a message containing `(login page)`.

#### Scenario: The Atypon login path

- **WHEN** the URL is `https://onlinelibrary.example/action/showLogin` or the same with a query string
- **THEN** the URL's gate look SHALL be `login`

##### Example: showLogin path is a login look

- **GIVEN** the URL `https://onlinelibrary.example/action/showLogin?redirectUri=%2Fdoi%2Fx`
- **WHEN** the URL's gate look is computed
- **THEN** it SHALL be `login`

##### Example: showlogin host label is not a login host

- **GIVEN** the URL `https://showlogin.uni.example/x`
- **WHEN** the URL's gate look is computed
- **THEN** it SHALL NOT be `login`

##### Example: showlogin inside a longer slug does not count

- **GIVEN** the URL `https://pub.example/doi/how-to-showlogin-errors`
- **WHEN** the URL's gate look is computed
- **THEN** it SHALL NOT be `login`

##### Example: A percent-encoded showLogin segment is a login look

- **GIVEN** the URL `https://pub.example/action/%73howLogin`, or `https://pub.example/action/show%4Cogin?x=1`
- **WHEN** the URL's gate look is computed
- **THEN** it SHALL be `login`

##### Example: A CAPTCHA on the showLogin page after navigation pauses the run

- **GIVEN** the tab, after navigating to the page's own PDF link, settles on `https://pub.example/action/showLogin` on the article site and the page text asks for a CAPTCHA
- **WHEN** the fetch command judges the tab
- **THEN** it SHALL exit 6 and its message SHALL contain `(login page)`

##### Example: A showLogin page on another host pauses the run

- **GIVEN** the tab, after navigation, settles on `https://other.example/action/showLogin`, an HTML page with no signal text
- **WHEN** the fetch command judges the tab
- **THEN** it SHALL exit 6, not hand the tab over as `left-site`

##### Example: A landing page at showLogin pauses the run

- **GIVEN** the DOI resolves to `https://pub.example/action/showLogin?redirectUri=%2Fdoi%2F10.1%2Fx`
- **WHEN** the fetch command judges the landing page
- **THEN** it SHALL exit 6 with a message containing `(login page)`, SHALL NOT navigate to a PDF link, and SHALL NOT record an attempt

##### Example: A page that turns into showLogin before navigation pauses the run

- **GIVEN** the landing page passed the URL check, and while its text is being read the tab moves to `https://pub.example/action/showLogin?redirectUri=x` on the article site, a page whose text asks for a CAPTCHA
- **WHEN** the fetch command judges the page it read again
- **THEN** it SHALL exit 6 with a message containing `(login page)` and print no `resume:` line
