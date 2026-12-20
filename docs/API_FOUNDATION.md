> **Scope:** this document covers the Google Drive/Sheets/Calendar provider adapter foundation only. It is not the general Laravel API contract or route reference; see [API and Integration Contracts](API_AND_INTEGRATION_CONTRACTS.md) and [Backend API Documentation](../backend/API_DOCUMENTATION.md).

# Google API Foundation

## Implemented contracts

- Authorized Google client factory
- Drive spreadsheet listing
- Sheets spreadsheet snapshot reader
- Calendar access verification

## Data access

Drive query:

```text
mimeType='application/vnd.google-apps.spreadsheet' and trashed=false
```

Sheets are requested with grid data because SCE eventually needs:

- effective cell values;
- formatting;
- background colors;
- merged ranges;
- row and column coordinates.

The current snapshot model stores effective values first. Color and merge extraction are
the next parser-foundation increment.

## Authorization behavior

The client factory first checks whether required scopes were already granted.
Interactive authorization is requested only when necessary.

On web, access tokens expire and API failures must be able to trigger reauthorization.
