@IsTest
private class PacificHavenResidentKnowledgeSearchTest {
    @IsTest
    static void blankSearchReturnsEmptyResult() {
        PacificHavenResidentKnowledgeSearch.Request req = new PacificHavenResidentKnowledgeSearch.Request();
        req.searchText = '  ';
        PacificHavenResidentKnowledgeSearch.Result res = PacificHavenResidentKnowledgeSearch.search(
            new List<PacificHavenResidentKnowledgeSearch.Request>{ req }
        )[0];
        System.assertEquals(0, res.sourceCount);
        System.assertEquals('', res.results);
        System.assertEquals('', res.sourceLinks);
    }

    @IsTest
    static void onlyResidentArticlesAreReturnedInRankOrder() {
        PacificHavenKnowledgeSearch.mockSqlResponses = new List<List<Object>>{
            // 1) ranked chunks: a leasing article ranks first, then two resident articles.
            new List<Object>{
                new List<Object>{ 'ka1', '0.99' },
                new List<Object>{ 'ka2', '0.95' },
                new List<Object>{ 'ka3', '0.90' }
            },
            // 2) article details: id, title, url name
            new List<Object>{
                new List<Object>{ 'ka1', 'Amenities', 'php-apartment-amenities' },
                new List<Object>{ 'ka2', 'Routine repair', 'php-resident-routine-repair' },
                new List<Object>{ 'ka3', 'Building emergency', 'php-resident-building-emergency' }
            },
            // 3) chunks, only for the articles that passed the filter
            new List<Object>{
                new List<Object>{ 'ka2', 'Routine repair\nSubmit a case.' },
                new List<Object>{ 'ka3', 'Building emergency\nCall the hotline.' }
            }
        };
        PacificHavenResidentKnowledgeSearch.Request req = new PacificHavenResidentKnowledgeSearch.Request();
        req.searchText = 'my faucet drips';

        PacificHavenResidentKnowledgeSearch.Result res = PacificHavenResidentKnowledgeSearch.search(
            new List<PacificHavenResidentKnowledgeSearch.Request>{ req }
        )[0];

        System.assertEquals(2, res.sourceCount);
        System.assert(res.results.startsWith('SOURCE 1: Routine repair'), res.results);
        System.assert(res.results.contains('SOURCE 2: Building emergency'), res.results);
        System.assert(!res.results.contains('Amenities'), res.results);
        System.assert(
            res.sourceLinks.contains('[1] [Routine repair](' + PacificHavenKnowledgeSearch.ARTICLE_BASE_URL + 'php-resident-routine-repair)'),
            res.sourceLinks
        );
        System.assert(!res.sourceLinks.contains('php-apartment-amenities'), res.sourceLinks);
    }

    @IsTest
    static void noResidentMatchReturnsEmptyResult() {
        PacificHavenKnowledgeSearch.mockSqlResponses = new List<List<Object>>{
            new List<Object>{ new List<Object>{ 'ka1', '0.99' } },
            new List<Object>{ new List<Object>{ 'ka1', 'Amenities', 'php-apartment-amenities' } }
        };
        PacificHavenResidentKnowledgeSearch.Request req = new PacificHavenResidentKnowledgeSearch.Request();
        req.searchText = 'pool';

        PacificHavenResidentKnowledgeSearch.Result res = PacificHavenResidentKnowledgeSearch.search(
            new List<PacificHavenResidentKnowledgeSearch.Request>{ req }
        )[0];

        System.assertEquals(0, res.sourceCount);
        System.assertEquals('', res.results);
        System.assertEquals('', res.sourceLinks);
    }

    @IsTest
    static void scopedSearchCapsResultsAtMaxArticles() {
        List<Object> ranked = new List<Object>();
        List<Object> details = new List<Object>();
        List<Object> chunks = new List<Object>();
        for (Integer i = 1; i <= 5; i++) {
            ranked.add(new List<Object>{ 'ka' + i, '0.9' });
            details.add(new List<Object>{ 'ka' + i, 'Resident ' + i, 'php-resident-' + i });
            chunks.add(new List<Object>{ 'ka' + i, 'Resident ' + i + '\nText ' + i });
        }
        PacificHavenKnowledgeSearch.mockSqlResponses = new List<List<Object>>{ ranked, details, chunks };

        PacificHavenKnowledgeSearch.Result res = PacificHavenKnowledgeSearch.searchScoped('anything', 'php-resident-');

        System.assertEquals(PacificHavenKnowledgeSearch.MAX_ARTICLES, res.sourceCount);
        System.assert(res.results.contains('SOURCE 3: Resident 3'), res.results);
        System.assert(!res.results.contains('SOURCE 4'), res.results);
    }
}
