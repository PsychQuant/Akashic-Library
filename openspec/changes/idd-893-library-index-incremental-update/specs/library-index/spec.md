## Purpose

The library index is a derived SQLite file built from the YAML records of one store. This capability defines when the index can be trusted, when an edit updates only the affected rows, when the whole index is rebuilt, and how a new index replaces the old one, so that the CLI, the MCP server and the App rely on one contract.

## ADDED Requirements

### Requirement: An incremental update SHALL produce the same index as a full rebuild

After works are edited in place or created, the index SHALL be updated either incrementally or by a full rebuild. When it is updated incrementally, every table SHALL hold the same rows that a full rebuild of the same files produces, except for the build time and internal row numbers. An incremental update SHALL read the edited works back from disk and SHALL NOT take their content from memory. Relations that other works hold towards an edited work SHALL be kept.

#### Scenario: Editing works in place

- **WHEN** a tag, reading status, relation, topic library membership or supplied field of one or more works is written and the update is incremental
- **THEN** the content of every table equals the content after a full rebuild of the same files
- **AND** the rows of works that were not edited are not rewritten

##### Example: tag added to a cited work

- **GIVEN** work `B` cites work `A`, and the index matches the files
- **WHEN** the tag `methods` is added to `A`
- **THEN** a search for the tag `methods` returns `A`
- **AND** the works citing `A` are still `B`
- **AND** a full rebuild produces the same rows in every table

#### Scenario: Creating works in a batch

- **WHEN** new works are created and the update is incremental
- **THEN** the new works are added, existing rows are kept, and the entry count grows by the number of works created

##### Example: two works created in one batch

- **GIVEN** an index that matches the files
- **WHEN** two works are created in one call
- **THEN** both are found by a search, the entry count is 2 higher, and a full rebuild produces the same rows in every table

---
### Requirement: The index SHALL be rebuilt in full whenever an incremental update cannot be proven safe

The following is a closed list. In each of these cases the index SHALL be rebuilt in full. A failure of an incremental update SHALL be reported to the caller only when the full rebuild also fails, or when the failure is that the publication lock was not obtained in time:

1. The index is missing, unreadable, of another schema version, or built for another store.
2. The source files no longer match the inventory recorded in the index, or that inventory cannot be taken.
3. The store holds a work file in the legacy layout.
4. The store holds at least one quarantined file.
5. An edited work is not located by exactly one row of the index, or the record read back has another UUID or citekey.
6. At least one file of a batch was not written.
7. A file outside the edit changed, or the index file was replaced, between preparation and publication.
8. The index file is not a plain standalone database: it is not a regular file, it has a leftover journal, or it holds triggers or views.
9. The file system holding the index does not support locking.

An incremental update SHALL NOT add, change or remove the schema of an existing index.

#### Scenario: A quarantined file is present

- **WHEN** a work is edited while the store holds a quarantined file
- **THEN** the edit succeeds and the index is rebuilt in full

##### Example: one quarantined file, then repaired

- **GIVEN** a store with works `A` and `C`, where the file of `C` cannot be decoded
- **WHEN** a tag is added to `A`, then the file of `C` is repaired, then a second and a third tag are added to `A`
- **THEN** the first two edits rebuild the index in full and the third updates it incrementally
- **AND** `A` is found by all three tags and `C` is found by its citekey

#### Scenario: Another file changes during the edit

- **WHEN** a file outside the edit changes after the edit was prepared and before the index is published
- **THEN** the prepared update is discarded and the published index contains both changes

##### Example: a second work gains a citation during the edit

- **GIVEN** an edit of `A` has been prepared
- **WHEN** another process writes `B` so that it cites `A`, and the edit of `A` is then written and indexed
- **THEN** the works citing `A` include `B`, and `A` is found by its new tag

#### Scenario: An incremental update fails part way

- **WHEN** an incremental update fails after it has changed part of its working copy
- **THEN** no partly updated index is published, no working copy is left behind, and the index is rebuilt in full

##### Example: a table is missing from the index

- **GIVEN** an edit of `A` has been prepared and the `tags` table is then dropped from the index
- **WHEN** the edit is written and indexed
- **THEN** `A` is found by its new tag, and the directory holds no working copy of the index

#### Scenario: An index of another schema version is present

- **WHEN** a work is edited while the index has another schema version
- **THEN** the index is replaced by a full rebuild and is not altered in place

##### Example: an index one version behind

- **GIVEN** an index file whose schema version is one lower than the current version
- **WHEN** a tag is added to `A`
- **THEN** the index file has been replaced, its schema version is the current one, and `A` is found by the tag

---
### Requirement: An index SHALL be trusted only while its recorded sources match the files on disk

A full rebuild and an incremental update SHALL record an inventory of the source files in the index. An operation that depends on external edits being visible SHALL compare that inventory with the files on disk and SHALL rebuild the index when they differ. The CLI commands `query` and `graph` do not depend on external edits being visible: they check only the schema version and the identity of the store, and MAY answer from an index older than such an edit. The inventory SHALL change when a source file is added, removed, replaced or modified, including a modification that keeps the size and the modification time. The inventory SHALL be used only to decide whether the index is current. It SHALL NOT be offered as a `StoreRevision` or as an identity of the content.

#### Scenario: A file is changed outside Akashic

- **WHEN** another program changes a record and Akashic next looks up a record or writes an edit
- **THEN** the change is visible in the result, and the index is rebuilt before it is trusted again

##### Example: size and modification time are kept

- **GIVEN** an index that matches the files
- **WHEN** another program rewrites the title of `B` with a title of the same length and restores the modification time, and a tag is then added to `A`
- **THEN** a search for the new title returns `B`

---
### Requirement: Reading one record SHALL decode only that record while the index is trusted

A lookup of one work, person or venue by its key SHALL locate the record through the index and SHALL take its content from the YAML file. The record SHALL be returned only when its UUID equals the one the index holds for that key. Relations held by other records SHALL come from the same index as the location. When the index is not trusted, the lookup SHALL rebuild it. When the index is replaced during the lookup, the lookup SHALL be repeated once and SHALL then report an error. A key that is not found SHALL be reported as absent only when the store holds no quarantined file. When the index cannot be rebuilt although the library itself can be read, a lookup whose answer needs no relation held by another record SHALL still be answered from the records that were read, and any other lookup SHALL report why the index could not be rebuilt.

#### Scenario: The key is not found

- **WHEN** a lookup finds no record for the key
- **THEN** the answer distinguishes a record that does not exist from one that cannot be determined because files are quarantined

##### Example: absent key with and without a quarantined file

| Quarantined files | Key | Reported as |
| ----------------- | --- | ----------- |
| 0 | `nobody2020x` | does not exist |
| 1 | `nobody2020x` | cannot be determined, 1 quarantined file |

#### Scenario: The index cannot be rebuilt

- **WHEN** a lookup finds the index out of date and the rebuild fails
- **THEN** a work or venue key that no record has is still reported as absent or undeterminable
- **AND** a lookup that needs relations held by other records reports the reason of the failure

##### Example: two works share a citekey

- **GIVEN** a store with two works that share the citekey `B`, so that the index cannot be built
- **WHEN** the work `nobody2020x` is looked up
- **THEN** the lookup reports that `nobody2020x` does not exist

---
### Requirement: A new index SHALL replace the old one only after its sources are checked again

A new index SHALL be prepared in a separate file and SHALL replace the old one in one atomic step, so that a reader sees either the complete old index or the complete new one. Immediately before the replacement, the source files SHALL be compared again with the inventory of the prepared index, and a prepared index whose sources have changed SHALL be discarded. After discarding a prepared index, a full rebuild SHALL count as complete when the published index already matches the source files, because another process has published it. Otherwise it SHALL be attempted again, three attempts in all, and SHALL then report an error without replacing the index.

The check and the replacement SHALL be performed under a lock shared by all processes that publish an index in the same directory. When the operating system reports that locking is not supported, a full rebuild SHALL be published without the lock and an incremental update SHALL be abandoned in favour of a full rebuild. When the lock is not obtained within 10 seconds, the index SHALL NOT be published and the operation that was publishing it SHALL report an error; a lookup is answered as the requirement on reading one record states. In every case the YAML files already written SHALL be kept. Creating works with `create-entry` or `akashic_create_entry`, and adding or removing library members with `library add`, `library remove` or `akashic_libraries`, SHALL return the report together with the index error instead of the error alone: repeating a creation would create the works a second time. The report names the created citekeys or the works written, and these CLI commands SHALL exit with a non-zero status. This requirement does not state what other operations report when the index is not updated.

#### Scenario: An older rebuild finishes after a newer edit

- **WHEN** a rebuild has read its sources, another process then writes an edit and publishes its index, and the rebuild then tries to publish
- **THEN** the older result is discarded and the published index contains the edit

##### Example: status set while a rebuild is running

- **GIVEN** process 1 has read all records for a rebuild
- **WHEN** process 2 sets the status of `B` to `published` and publishes its index, and process 1 then finishes
- **THEN** the index reports the status of `B` as `published`

#### Scenario: Another process has already published a matching index

- **WHEN** a prepared index is discarded and the published index already matches the source files
- **THEN** the rebuild counts as complete and no further index is prepared

##### Example: the second attempt loses to a published index

- **GIVEN** another process writes to `B` each time a rebuild is about to publish, and publishes its own index after the second write
- **WHEN** the index is rebuilt
- **THEN** the rebuild succeeds after two attempts and the published index is trusted

#### Scenario: Locking is not supported

- **WHEN** the operating system reports that the directory of the index cannot be locked
- **THEN** edits and rebuilds succeed, and each edit rebuilds the index in full

##### Example: edit on a file system without locking

- **GIVEN** locking the directory of the index returns `ENOTSUP`
- **WHEN** a tag is added to `A`
- **THEN** the call succeeds, `A` is found by the tag, and the index was rebuilt in full

#### Scenario: The lock is held for too long

- **WHEN** another process holds the lock until the waiting time ends
- **THEN** the operation reports an error, the previous index is unchanged, and the edited YAML file is kept

##### Example: lock never released

- **GIVEN** another process holds the lock and does not release it
- **WHEN** a tag is added to `A`
- **THEN** the call reports an error, the bytes of the index file are unchanged, and the YAML file of `A` holds the tag

##### Example: works created while the lock is held

- **GIVEN** another process holds the lock and does not release it
- **WHEN** a work is created
- **THEN** the report names the citekey of the new work and states that the index was not updated, and the store holds one new work

#### Scenario: The index file cannot be replaced after works were created

- **WHEN** `create-entry` or `akashic_create_entry` has written works and replacing the index file fails
- **THEN** the works are kept, and the report names them and the reason of the failure

##### Example: a work created on the CLI while the index file cannot be replaced

- **GIVEN** the path of the index file is occupied by a directory that is not empty
- **WHEN** `create-entry` creates a work
- **THEN** the output names the citekey of the new work and says not to repeat the command, and the exit status is not zero

---
### Requirement: The doctor SHALL report whether incremental updates are available

After it has rebuilt the index, `doctor` SHALL report on both the CLI and the MCP server whether the next edit of a work can be updated incrementally, and SHALL name every reason when it cannot. Both SHALL present the result of the same check. The reasons SHALL be a closed list: quarantined files with their number, work files in the legacy layout, a file system without locking, and an inventory of the source files that cannot be taken. The CLI SHALL print the line in both cases. The MCP response SHALL carry the key `incrementalIndex` with `available` and `reasons`. When `doctor` does not rebuild the index because of cross-record errors, neither SHALL report this item.

#### Scenario: Doctor runs on stores in different states

- **WHEN** `doctor` has rebuilt the index
- **THEN** the CLI line and the MCP key state the same availability and the same reasons

##### Example: availability by store state

| Store state | `available` | Reasons |
| ----------- | ----------- | ------- |
| no quarantined file, no legacy work file | true | none |
| 1 quarantined file | false | 1 quarantined file |
| 1 work file in the legacy layout | false | legacy layout |
| locking returns `ENOTSUP` | false | locking not supported |
| 1 quarantined file and 1 legacy work file | false | both reasons |
