/**
 * Agent action for the Tenant_Concierge agent: the same grounded Data Cloud knowledge search as
 * PacificHavenKnowledgeSearch, limited to the resident articles (url name starts with php-resident-).
 * It returns numbered source text plus a ready-made Markdown link for each source, so the agent can
 * end its reply with clickable "Sources:" lines. Residents open the links after signing in to the portal.
 */
public without sharing class PacificHavenResidentKnowledgeSearch {
    @TestVisible private static final String RESIDENT_URL_PREFIX = 'php-resident-';

    public class Request {
        @InvocableVariable(required=true label='Search Text' description='The resident message to search for.')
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

    @InvocableMethod(
        label='Search Pacific Haven Resident Knowledge'
        description='Finds published resident knowledge article text for a question and returns numbered sources with links.'
    )
    public static List<Result> search(List<Request> requests) {
        List<Result> out = new List<Result>();
        for (Request req : requests) {
            PacificHavenKnowledgeSearch.Result found = PacificHavenKnowledgeSearch.searchScoped(
                req == null ? null : req.searchText,
                RESIDENT_URL_PREFIX
            );
            Result res = new Result();
            res.results = found.results;
            res.sourceLinks = found.sourceLinks;
            res.sourceCount = found.sourceCount;
            out.add(res);
        }
        return out;
    }
}