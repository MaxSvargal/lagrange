## ADDED Requirements

### Requirement: `assets/FR-025` - an uploaded file is scanned before anyone can read it

When a product configures a scanner, every file a person uploads SHALL
be scanned before its asset becomes stored, and no route SHALL serve it
before then. An infected file SHALL be refused naming the signature
found, and SHALL leave neither a row nor an object. While the scanner
does not answer, a new upload SHALL be refused with a message that says
uploads are paused because the file scanner is not answering, nothing
SHALL be written, and an alert SHALL fire; files already stored SHALL
still be served. With no scanner configured, uploads SHALL behave as
they do without this requirement.

#### Scenario: a clean file {#assets/FR-025/S1}
- **GIVEN** a configured scanner that answers clean
- **WHEN** a member uploads a PNG
- **THEN** the asset is stored and served, and the scanner was called with the file's bytes

#### Scenario: an infected file {#assets/FR-025/S2}
- **GIVEN** a configured scanner that answers infected with signature `Eicar-Test-Signature`
- **WHEN** a member uploads the file
- **THEN** the upload is refused naming `Eicar-Test-Signature`, and no asset row and no object exist for it

#### Scenario: the scanner is down {#assets/FR-025/S3}
- **GIVEN** a configured scanner whose socket refuses connections, and one asset stored before
- **WHEN** a member uploads a file and then opens the stored asset
- **THEN** the upload is refused saying uploads are paused because the file scanner is not answering, nothing is written, an alert names the scanner, and the stored asset is served

#### Scenario: a direct upload is scanned at confirm {#assets/FR-025/S4}
- **GIVEN** a configured scanner that answers infected, and a direct upload whose parts reached the store
- **WHEN** the upload is confirmed
- **THEN** the confirm is refused naming the signature, the object is deleted, and the asset is never served

#### Scenario: no scanner configured {#assets/FR-025/S5}
- **GIVEN** no scanner in config
- **WHEN** a member uploads a PNG
- **THEN** the asset is stored as before and nothing is scanned
