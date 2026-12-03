/**
 * Agent action for the Leasing Assistant: one grounded search across both Pacific Haven sources.
 *
 *   1. Resident handbook PDF sections (PacificHavenSupportKBSearch), public handbook link.
 *   2. Published portal Knowledge articles (PacificHavenKnowledgeSearch), resident portal link.
 *
 * Why this exists: the standard Knowledge action and retriever actions fail in this org with
 * "AI Gateway request failed with status 502". Both underlying classes use Data Cloud hybrid
 * search directly. This class merges their results into one numbered list (handbook first),
 * where every source has a clickable Markdown LINK line. If one search fails, the other's
 * results are still returned.
 */
public without sharing class PacificHavenLeasingKBSearch {

    public class Request {
        @InvocableVariable(required=true label='Search Text' description='The guest question to search for.')
        public String searchText;
    }

    public class Result {
        @InvocableVariable(label='Results' description='Numbered sources (SOURCE 1, SOURCE 2, ...), handbook sections first, then portal articles. Each has a LINK line with a clickable Markdown link. Empty when nothing was found.')
        public String results;
        @InvocableVariable(label='Source Links' description='Clickable Markdown links for the sources, one per line, numbered like the results.')
        public String sourceLinks;
        @InvocableVariable(label='Source Count')
        public Integer sourceCount;
    }

    @InvocableMethod(
        label='Search Pacific Haven Leasing Knowledge'
        description='Finds Pacific Haven resident handbook sections and published portal articles for a question and returns numbered sources with clickable links.'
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

        List<String> blocks = new List<String>();
        List<String> links = new List<String>();

        // 1. Handbook sections. Already numbered from 1 with Markdown LINK lines.
        try {
            PacificHavenSupportKBSearch.Request hReq = new PacificHavenSupportKBSearch.Request();
            hReq.searchText = searchText;
            PacificHavenSupportKBSearch.Result h =
                PacificHavenSupportKBSearch.search(new List<PacificHavenSupportKBSearch.Request>{ hReq })[0];
            if (h.sourceCount != null && h.sourceCount > 0) {
                blocks.add(h.results);
                links.add(h.sourceLinks);
                res.sourceCount += h.sourceCount;
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Handbook search failed: ' + e.getMessage());
        }

        // 2. Portal articles. Renumber after the handbook sections and make their LINK lines Markdown.
        try {
            PacificHavenKnowledgeSearch.Request aReq = new PacificHavenKnowledgeSearch.Request();
            aReq.searchText = searchText;
            PacificHavenKnowledgeSearch.Result a =
                PacificHavenKnowledgeSearch.search(new List<PacificHavenKnowledgeSearch.Request>{ aReq })[0];
            if (a.sourceCount != null && a.sourceCount > 0) {
                Integer offset = res.sourceCount;
                List<String> articleLinks = stripNumbers(a.sourceLinks);
                blocks.add(renumberArticles(a.results, offset, articleLinks));
                List<String> numbered = new List<String>();
                for (Integer i = 0; i < articleLinks.size(); i++) {
                    numbered.add('[' + (offset + i + 1) + '] ' + articleLinks[i]);
                }
                links.add(String.join(numbered, '\n'));
                res.sourceCount += a.sourceCount;
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Article search failed: ' + e.getMessage());
        }

        res.results = String.join(blocks, '\n\n');
        res.sourceLinks = String.join(links, '\n');
        return res;
    }

    // "[2] [Title](url)" lines -> "[Title](url)", in order.
    @TestVisible
    private static List<String> stripNumbers(String sourceLinks) {
        List<String> out = new List<String>();
        if (String.isBlank(sourceLinks)) {
            return out;
        }
        for (String line : sourceLinks.split('\n')) {
            String clean = line.trim();
            if (clean.length() == 0) {
                continue;
            }
            out.add(clean.replaceFirst('^\\[\\d+\\]\\s*', ''));
        }
        return out;
    }

    // Shifts "SOURCE k:" numbers by offset and turns the k-th "LINK: url" line into "LINK: [Title](url)".
    @TestVisible
    private static String renumberArticles(String results, Integer offset, List<String> markdownLinks) {
        List<String> lines = new List<String>();
        Integer linkIndex = 0;
        Pattern sourceLine = Pattern.compile('^SOURCE (\\d+): (.*)$');
        for (String line : results.split('\n')) {
            Matcher m = sourceLine.matcher(line);
            if (m.matches()) {
                lines.add('SOURCE ' + (Integer.valueOf(m.group(1)) + offset) + ': ' + m.group(2));
            } else if (line.startsWith('LINK: ')) {
                lines.add('LINK: ' + (linkIndex < markdownLinks.size() ? markdownLinks[linkIndex] : line.substring(6)));
                linkIndex++;
            } else {
                lines.add(line);
            }
        }
        return String.join(lines, '\n');
    }
}