# Response to Rod

The publication is `../../Compeer-Response-to-Rod-Resiliency-Questions.docx`.
It answers Rod's 13 questions, summarizes the 11 current patterns and explains
the proposed profile/default/override design without claiming it is implemented.
Relevant DR-framework context is included; the framework and pattern code are
unchanged. Proposed targets/open decisions are not promoted into approvals.

`response.json` is the editable text and reference source. `build_response.py`
creates native Word headings, paragraphs, hyperlinks and the baseline table.
`evidence.json` records input/output hashes and binds the response to the
reviewed illustrated Word and compact Draw.io. The builder refuses to overwrite
unmanaged Word edits. Merge them into the source before regeneration.

Run from `module-composition-2.0` with the bundled Python runtime:

```sh
/path/to/bundled/python3 -B visual-sources/rod-response/build_response.py
/path/to/bundled/python3 -B -m unittest discover \
  -s visual-sources/rod-response -p 'test_*.py'
```

Optional `ROD_REQUEST_FILE` and `DR_FRAMEWORK_FILE` environment variables verify
local copies of the supplied source documents against the reviewed hashes.
The sources are not uploaded, copied into the repository or altered. Rebuilding
from the reviewed response data does not re-read the framework unless supplied.

Native Word rendering and page inspection use the bundled document skill;
internal PNG/PDF proofs stay in `/private/tmp/compeer-rod-response-review`, not
in the module folder. No caches, installed dependencies or temporary exports
are included here. Service references are native hyperlinks in Word.

## Verification

December 17: the final five-page Word was rendered and every page inspected.
The two unchanged final pages match already inspected proof hashes. All 13
question IDs and 11 pattern names survive the final PDF rendering; there are no
blank pages. The response contains 1,668 prose/table words and is about 44 KB.

Ten response tests passed, alongside 88 existing publication/design-assessment
checks, with no skips. The reviewed Word, six-page Draw.io, pattern sources and
architect's framework remain unchanged. This is not a new Terraform deployment,
security scan or live recovery test.
