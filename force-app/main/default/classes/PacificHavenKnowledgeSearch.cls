/**
 * Agent action: grounded knowledge search over the Pacific Haven articles Data Cloud search index.
 *
 * Why this exists: the standard Knowledge action and the retriever action both fail in this org
 * with "AI Gateway request failed with status 502" at their answer-generation step. Hybrid search
 * itself works, so this action runs the retrieval only and returns numbered source text plus a
 * ready-made Markdown link for each source. The agent's own model writes the answer from it.
 *
 * Only Online articles are returned; archived versions stay in the index but must not be cited.
 */
public without sharing class PacificHavenKnowledgeSearch {
    @TestVisible private static final String INDEX_DMO = 'KA_Pacific_Haven_Articles_index__dlm';
    @TestVisible private static final String CHUNK_DMO = 'KA_Pacific_Haven_Articles_chunk__dlm';
    @TestVisible private static final String ARTICLE_DMO = 'ssot__KnowledgeArticleVersion__dlm';
    // Residents open this link after signing in to the portal.
    @TestVisible private static final String ARTICLE_BASE_URL =
        'https://orgfarm-510d8cdfb2.test1.my.pc-rnd.site.com/pacifichaven/s/article/';
    @TestVisible private static final Integer CHUNKS_TO_SEARCH = 20;
    @TestVisible private static final Integer MAX_ARTICLES = 3;
    // When a search is limited to articles whose url name starts with a prefix (for example the resident
    // articles), look at more chunks and more candidate articles so other articles cannot crowd them out.
    @TestVisible private static final Integer SCOPED_CHUNKS_TO_SEARCH = 60;
    @TestVisible private static final Integer SCOPED_CANDIDATE_ARTICLES = 12;
    @TestVisible private static final Integer MAX_CHARS_PER_ARTICLE = 2500;

    public class Request {
        @InvocableVariable(required=true label='Search Text' description='The guest question to search for.')
        public String searchText;
    }

    public class Result {
        @InvocableVariable(label='Results' description='Numbered source text. Empty when nothing was found.')
        public String results;
        @InvocableVariable(label='Source Links' description='Markdown links for the sources, one per line, numbered like the results.')
        public String sourceLinks;
        @InvocableVariable(label='Source Count')
        public Integer sourceCount;
    }

    @TestVisible
    private class Article {
        @TestVisible String id;
        @TestVisible String title;
        @TestVisible String urlName;
        @TestVisible String url;
        @TestVisible List<String> lines = new List<String>();
    }

    @InvocableMethod(
        label='Search Pacific Haven Knowledge'
        description='Finds published Pacific Haven knowledge article text for a question and returns numbered sources with links.'
    )
    public static List<Result> search(List<Request> requests) {
        List<Result> out = new List<Result>();
        for (Request req : requests) {
            out.add(searchOne(req == null ? null : req.searchText, null));
        }
        return out;
    }

    // Same search, limited to articles whose url name starts with urlNamePrefix (blank means all articles).
    public static Result searchScoped(String searchText, String urlNamePrefix) {
        return searchOne(searchText, urlNamePrefix);
    }

    private static Result searchOne(String searchText, String urlNamePrefix) {
        Result res = new Result();
        res.results = '';
        res.sourceLinks = '';
        res.sourceCount = 0;
        if (String.isBlank(searchText)) {
            return res;
        }

        Boolean scoped = String.isNotBlank(urlNamePrefix);
        List<String> articleIds = rankedOnlineArticleIds(
            searchText,
            scoped ? SCOPED_CHUNKS_TO_SEARCH : CHUNKS_TO_SEARCH,
            scoped ? SCOPED_CANDIDATE_ARTICLES : MAX_ARTICLES
        );
        if (articleIds.isEmpty()) {
            return res;
        }
        Map<String, Article> articles = loadArticles(articleIds, urlNamePrefix);
        // Keep the best matches that passed the url name filter, in rank order.
        List<String> orderedIds = new List<String>();
        for (String id : articleIds) {
            if (articles.containsKey(id) && orderedIds.size() < MAX_ARTICLES) {
                orderedIds.add(id);
            }
        }
        return format(orderedIds, articles);
    }

    // Article ids (version ids) of published articles, best match first.
    private static List<String> rankedOnlineArticleIds(String searchText, Integer chunksToSearch, Integer maxIds) {
        String sql =
            'SELECT c.SourceRecordId__c, h.hybrid_score__c ' +
            'FROM hybrid_search(TABLE(' + INDEX_DMO + '), \'' + sqlLiteral(searchText) + '\', \'\', ' + chunksToSearch + ') h ' +
            'JOIN ' + CHUNK_DMO + ' c ON h.RecordId__c = c.RecordId__c ' +
            'WHERE h.KnowledgePublicationStatus__c = \'Online\' ' +
            'ORDER BY h.hybrid_score__c DESC';
        List<String> ids = new List<String>();
        for (Object row : runSql(sql)) {
            String id = String.valueOf(((List<Object>) row)[0]);
            if (!ids.contains(id)) {
                ids.add(id);
            }
            if (ids.size() == maxIds) {
                break;
            }
        }
        return ids;
    }

    // Loads title, link and text. When urlNamePrefix is set, articles whose url name does not start with it are dropped.
    private static Map<String, Article> loadArticles(List<String> articleIds, String urlNamePrefix) {
        String idList = inList(articleIds);
        Map<String, Article> articles = new Map<String, Article>();

        for (Object row : runSql(
            'SELECT a.ssot__Id__c, a.ssot__Name__c, a.ssot__URL__c FROM ' + ARTICLE_DMO + ' a ' +
            'WHERE a.ssot__Id__c IN (' + idList + ')'
        )) {
            List<Object> cols = (List<Object>) row;
            String urlName = String.valueOf(cols[2]);
            if (String.isNotBlank(urlNamePrefix) && !urlName.startsWith(urlNamePrefix)) {
                continue;
            }
            Article a = new Article();
            a.id = String.valueOf(cols[0]);
            a.title = String.valueOf(cols[1]);
            a.urlName = urlName;
            a.url = ARTICLE_BASE_URL + urlName;
            articles.put(a.id, a);
        }
        if (articles.isEmpty()) {
            return articles;
        }

        for (Object row : runSql(
            'SELECT c.SourceRecordId__c, c.Chunk__c FROM ' + CHUNK_DMO + ' c ' +
            'WHERE c.SourceRecordId__c IN (' + inList(new List<String>(articles.keySet())) + ') ' +
            'ORDER BY c.SourceRecordId__c, c.ChunkSequenceNumber__c'
        )) {
            List<Object> cols = (List<Object>) row;
            Article a = articles.get(String.valueOf(cols[0]));
            if (a == null || cols[1] == null) {
                continue;
            }
            for (String line : String.valueOf(cols[1]).split('\n')) {
                String clean = line.trim();
                // Each field is chunked separately, so the title and question repeat. Keep each line once.
                if (clean.length() > 0 && !a.lines.contains(clean)) {
                    a.lines.add(clean);
                }
            }
        }
        return articles;
    }

    @TestVisible
    private static Result format(List<String> orderedIds, Map<String, Article> articles) {
        Result res = new Result();
        List<String> blocks = new List<String>();
        List<String> links = new List<String>();
        Integer n = 0;
        for (String id : orderedIds) {
            Article a = articles.get(id);
            if (a == null || String.isBlank(a.title)) {
                continue;
            }
            n++;
            String text = String.join(a.lines, '\n');
            if (text.length() > MAX_CHARS_PER_ARTICLE) {
                text = text.substring(0, MAX_CHARS_PER_ARTICLE);
            }
            blocks.add('SOURCE ' + n + ': ' + a.title + '\nLINK: ' + a.url + '\n' + text);
            links.add('[' + n + '] [' + a.title + '](' + a.url + ')');
        }
        res.results = String.join(blocks, '\n\n');
        res.sourceLinks = String.join(links, '\n');
        res.sourceCount = n;
        return res;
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
        // Each row is a wrapper; the column values are in rowData.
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

    // Ids come back from our own query. Keep only id characters before putting them in the next one.
    @TestVisible
    private static String inList(List<String> ids) {
        List<String> quoted = new List<String>();
        for (String id : ids) {
            quoted.add('\'' + id.replaceAll('[^A-Za-z0-9]', '') + '\'');
        }
        return String.join(quoted, ',');
    }
}