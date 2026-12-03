/**
 * Agent action: grounded search over the Pacific Haven Support Knowledge Base (Files data library,
 * one file per resident handbook section).
 *
 * Why this exists: in this org the retriever action and prompt-template retrievers fail with
 * "AI Gateway request failed with status 502". Hybrid search on the Data Cloud search index works,
 * so this action runs the retrieval only and returns numbered handbook sections. The agent's own
 * model writes the answer from them.
 */
public without sharing class PacificHavenSupportKBSearch {
    @TestVisible private static final String INDEX_DMO = 'ADL_Pacific_Haven_S_index__dlm';
    @TestVisible private static final String CHUNK_DMO = 'ADL_Pacific_Haven_S_chunk__dlm';
    @TestVisible private static final Integer CHUNKS_TO_SEARCH = 10;
    @TestVisible private static final Integer MAX_SECTIONS = 3;
    @TestVisible private static final Integer MAX_CHARS_PER_SECTION = 4000;
    // Public view link to the resident handbook PDF (Salesforce Files public link).
    @TestVisible private static final String HANDBOOK_URL =
        'https://orgfarm-510d8cdfb2.test1.my.pc-rnd.salesforce.com/sfc/p/VW00000HxJmX/a/VW0000002Acn/wsAg5WgTYuSlFrd5n6CNZqFPpECNV7Xsd0nafFhZWSM';
    // Handbook page where each section file starts, keyed by the file name prefix.
    @TestVisible private static final Map<String, Integer> PAGE_BY_FILE_PREFIX = new Map<String, Integer>{
        '01' => 1, '02' => 2, '03' => 3, '04' => 3, '05' => 4,
        '06' => 4, '07' => 5, '08' => 5, '09' => 6, '10' => 6
    };

    public class Request {
        @InvocableVariable(required=true label='Search Text' description='The user question to search for.')
        public String searchText;
    }

    public class Result {
        @InvocableVariable(label='Results' description='Numbered handbook sections, best match first. Empty when nothing was found.')
        public String results;
        @InvocableVariable(label='Source Links' description='Clickable Markdown links to the handbook for each source, one per line, numbered like the results.')
        public String sourceLinks;
        @InvocableVariable(label='Source Count')
        public Integer sourceCount;
    }

    @InvocableMethod(
        label='Search Pacific Haven Support KB'
        description='Finds the Pacific Haven resident handbook sections that best match a question and returns their text as numbered sources.'
    )
    public static List<Result> search(List<Request> requests) {
        List<Result> out = new List<Result>();
        for (Request req : requests) {
            out.add(searchOne(req == null ? null : req.searchText));
        }
        return out;
    }

    private static Result searchOne(String searchText) {
        Result res = new Result();
        res.results = '';
        res.sourceLinks = '';
        res.sourceCount = 0;
        if (String.isBlank(searchText)) {
            return res;
        }
        List<String> sourceIds = rankedSourceIds(searchText);
        if (sourceIds.isEmpty()) {
            return res;
        }
        Map<String, List<String>> textBySource = loadSectionText(sourceIds);
        return format(sourceIds, textBySource);
    }

    // Source file ids, best match first, at most MAX_SECTIONS.
    private static List<String> rankedSourceIds(String searchText) {
        String sql =
            'SELECT c.SourceRecordId__c, h.hybrid_score__c ' +
            'FROM hybrid_search(TABLE(' + INDEX_DMO + '), \'' + sqlLiteral(searchText) + '\', \'\', ' + CHUNKS_TO_SEARCH + ') h ' +
            'JOIN ' + CHUNK_DMO + ' c ON h.RecordId__c = c.RecordId__c ' +
            'ORDER BY h.hybrid_score__c DESC';
        List<String> ids = new List<String>();
        for (Object row : runSql(sql)) {
            String id = String.valueOf(((List<Object>) row)[0]);
            if (!ids.contains(id)) {
                ids.add(id);
            }
            if (ids.size() == MAX_SECTIONS) {
                break;
            }
        }
        return ids;
    }

    // Full text of each matched section, chunks in order.
    private static Map<String, List<String>> loadSectionText(List<String> sourceIds) {
        Map<String, List<String>> textBySource = new Map<String, List<String>>();
        for (Object row : runSql(
            'SELECT c.SourceRecordId__c, c.Chunk__c FROM ' + CHUNK_DMO + ' c ' +
            'WHERE c.SourceRecordId__c IN (' + inList(sourceIds) + ') ' +
            'ORDER BY c.SourceRecordId__c, c.ChunkSequenceNumber__c'
        )) {
            List<Object> cols = (List<Object>) row;
            if (cols[1] == null) {
                continue;
            }
            String id = String.valueOf(cols[0]);
            if (!textBySource.containsKey(id)) {
                textBySource.put(id, new List<String>());
            }
            textBySource.get(id).add(String.valueOf(cols[1]));
        }
        return textBySource;
    }

    @TestVisible
    private static Result format(List<String> orderedIds, Map<String, List<String>> textBySource) {
        Result res = new Result();
        List<String> blocks = new List<String>();
        List<String> links = new List<String>();
        Integer n = 0;
        for (String id : orderedIds) {
            List<String> parts = textBySource.get(id);
            if (parts == null || parts.isEmpty()) {
                continue;
            }
            n++;
            String text = String.join(parts, '\n').replace('&quot;', '"').replace('&amp;', '&');
            if (text.length() > MAX_CHARS_PER_SECTION) {
                text = text.substring(0, MAX_CHARS_PER_SECTION);
            }
            String link = sourceLink(id, sectionTitle(id, text));
            blocks.add('SOURCE ' + n + ': ' + sectionTitle(id, text) + '\nLINK: ' + link + '\n' + text);
            links.add('[' + n + '] ' + link);
        }
        res.results = String.join(blocks, '\n\n');
        res.sourceLinks = String.join(links, '\n');
        res.sourceCount = n;
        return res;
    }

    // Markdown link to the public handbook, labelled with the section and its page.
    @TestVisible
    private static String sourceLink(String sourceId, String title) {
        String prefix = sourceId.substringAfterLast('/').left(2);
        Integer page = PAGE_BY_FILE_PREFIX.get(prefix);
        String label = title + (page == null ? '' : ' (handbook page ' + page + ')');
        return '[' + label.replace('[', '(').replace(']', ')') + '](' + HANDBOOK_URL + ')';
    }

    // Uses the "# Title" header line written into each file; falls back to the file name.
    @TestVisible
    private static String sectionTitle(String sourceId, String text) {
        for (String line : text.split('\n')) {
            String clean = line.trim();
            if (clean.startsWith('# ')) {
                Integer cut = clean.indexOf(' Document:');
                return (cut > 0 ? clean.substring(2, cut) : clean.substring(2)).trim();
            }
        }
        return sourceId.substringAfterLast('/').removeEnd('.txt');
    }

    // Tests cannot reach Data Cloud, so they queue canned responses here, one per query in order.
    @TestVisible private static List<List<Object>> mockSqlResponses;

    private static List<Object> runSql(String sql) {
        if (Test.isRunningTest() && mockSqlResponses != null && !mockSqlResponses.isEmpty()) {
            return mockSqlResponses.remove(0);
        }
        ConnectApi.CdpQueryInput input = new ConnectApi.CdpQueryInput();
        input.sql = sql;
        ConnectApi.CdpQueryOutputV2 output = ConnectApi.CdpQuery.queryAnsiSqlV2(input);
        List<Object> rows = new List<Object>();
        if (output.data != null) {
            for (ConnectApi.CdpQueryV2Row row : output.data) {
                rows.add(row.rowData);
            }
        }
        return rows;
    }

    // Data Cloud SQL escapes a quote by doubling it.
    @TestVisible
    private static String sqlLiteral(String value) {
        return value.replace('\'', '\'\'');
    }

    // Source ids come back from our own query (file id + "/" + file name). Keep only safe characters.
    @TestVisible
    private static String inList(List<String> ids) {
        List<String> quoted = new List<String>();
        for (String id : ids) {
            quoted.add('\'' + id.replaceAll('[^A-Za-z0-9_./-]', '') + '\'');
        }
        return String.join(quoted, ',');
    }
}