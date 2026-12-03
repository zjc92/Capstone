/**
 * Agent action for the Tenant Concierge: grounded search over the resident-only Knowledge articles
 * (url names starting with "php-resident-").
 *
 * Why this exists: the standard Knowledge action and retriever actions fail in this org with
 * "AI Gateway request failed with status 502". PacificHavenKnowledgeSearch runs Data Cloud hybrid
 * search directly and only returns published (Online) articles. This class scopes it to resident
 * articles and returns them in the Article / Link / text layout the Tenant Concierge reads, best
 * match first. Each Link line is a clickable Markdown link to the article on the resident portal.
 */
public without sharing class PacificHavenResidentKBSearch {
    @TestVisible private static final String RESIDENT_PREFIX = 'php-resident-';

    public class Request {
        @InvocableVariable(required=true label='Search Text' description='The resident message to search for.')
        public String searchText;
    }

    public class Result {
        @InvocableVariable(label='Articles' description='Matching resident articles, best match first. Each starts with an Article: line and a Link: line with a clickable Markdown link.')
        public String articles;
        @InvocableVariable(label='Article Count')
        public Integer article_count;
    }

    @InvocableMethod(
        label='Search Pacific Haven Resident Articles'
        description='Finds the published resident articles that best match a resident message and returns their text with clickable links.'
    )
    public static List<Result> search(List<Request> requests) {
        List<Result> out = new List<Result>();
        for (Request req : requests) {
            Result res = new Result();
            res.articles = '';
            res.article_count = 0;
            String q = req == null ? null : req.searchText;
            if (String.isNotBlank(q)) {
                PacificHavenKnowledgeSearch.Result r = PacificHavenKnowledgeSearch.searchScoped(q, RESIDENT_PREFIX);
                if (r != null && r.sourceCount != null && r.sourceCount > 0) {
                    res.articles = toArticleLayout(r.results, r.sourceLinks);
                    res.article_count = r.sourceCount;
                }
            }
            out.add(res);
        }
        return out;
    }

    // "SOURCE n: Title" / "LINK: url" / text  ->  "Article: Title" / "Link: [Title](url)" / text
    @TestVisible
    private static String toArticleLayout(String results, String sourceLinks) {
        List<String> markdown = new List<String>();
        if (String.isNotBlank(sourceLinks)) {
            for (String line : sourceLinks.split('\n')) {
                if (String.isNotBlank(line)) {
                    markdown.add(line.trim().replaceFirst('^\\[\\d+\\]\\s*', ''));
                }
            }
        }
        List<String> lines = new List<String>();
        Integer linkIndex = 0;
        Pattern sourceLine = Pattern.compile('^SOURCE \\d+: (.*)$');
        for (String line : results.split('\n')) {
            Matcher m = sourceLine.matcher(line);
            if (m.matches()) {
                lines.add('Article: ' + m.group(1));
            } else if (line.startsWith('LINK: ')) {
                lines.add('Link: ' + (linkIndex < markdown.size() ? markdown[linkIndex] : line.substring(6)));
                linkIndex++;
            } else {
                lines.add(line);
            }
        }
        return String.join(lines, '\n');
    }
}