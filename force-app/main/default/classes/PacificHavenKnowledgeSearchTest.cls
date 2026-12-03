@IsTest
private class PacificHavenKnowledgeSearchTest {
    @IsTest
    static void blankSearchReturnsEmptyResult() {
        PacificHavenKnowledgeSearch.Request req = new PacificHavenKnowledgeSearch.Request();
        req.searchText = '   ';
        List<PacificHavenKnowledgeSearch.Result> out = PacificHavenKnowledgeSearch.search(
            new List<PacificHavenKnowledgeSearch.Request>{ req }
        );
        System.assertEquals(1, out.size());
        System.assertEquals('', out[0].results);
        System.assertEquals('', out[0].sourceLinks);
        System.assertEquals(0, out[0].sourceCount);
    }

    @IsTest
    static void searchReturnsOnlineArticlesWithLinksAndDedupedText() {
        PacificHavenKnowledgeSearch.mockSqlResponses = new List<List<Object>>{
            // 1) ranked chunks: article id, score. Two chunks of ka1, one of ka2.
            new List<Object>{
                new List<Object>{ 'ka1', '0.99' },
                new List<Object>{ 'ka1', '0.95' },
                new List<Object>{ 'ka2', '0.90' }
            },
            // 2) article details: id, title, url name
            new List<Object>{
                new List<Object>{ 'ka1', 'Amenities', 'php-amenities' },
                new List<Object>{ 'ka2', 'Parking', 'php-parking' }
            },
            // 3) chunks: article id, chunk text. Title repeats across chunks and must appear once.
            new List<Object>{
                new List<Object>{ 'ka1', 'Amenities\nWhat is included?' },
                new List<Object>{ 'ka1', 'Amenities\nA patio and a pool.' },
                new List<Object>{ 'ka2', 'Parking\nOne space.' },
                new List<Object>{ 'ka9', 'Not requested' },
                new List<Object>{ 'ka2', null }
            }
        };
        PacificHavenKnowledgeSearch.Request req = new PacificHavenKnowledgeSearch.Request();
        req.searchText = 'What\'s included?';

        PacificHavenKnowledgeSearch.Result res = PacificHavenKnowledgeSearch.search(
            new List<PacificHavenKnowledgeSearch.Request>{ req }
        )[0];

        System.assertEquals(2, res.sourceCount);
        System.assert(res.results.startsWith('SOURCE 1: Amenities'), res.results);
        // The repeated "Amenities" title line is kept once, so the next chunk's text follows directly.
        System.assert(res.results.contains('Amenities\nWhat is included?\nA patio and a pool.'), res.results);
        System.assert(res.results.contains('SOURCE 2: Parking'), res.results);
        System.assert(!res.results.contains('Not requested'), res.results);
        System.assert(res.sourceLinks.contains('[1] [Amenities](' + PacificHavenKnowledgeSearch.ARTICLE_BASE_URL + 'php-amenities)'), res.sourceLinks);
    }

    @IsTest
    static void searchWithNoOnlineMatchesReturnsEmptyResult() {
        PacificHavenKnowledgeSearch.mockSqlResponses = new List<List<Object>>{ new List<Object>() };
        PacificHavenKnowledgeSearch.Request req = new PacificHavenKnowledgeSearch.Request();
        req.searchText = 'pets';

        PacificHavenKnowledgeSearch.Result res = PacificHavenKnowledgeSearch.search(
            new List<PacificHavenKnowledgeSearch.Request>{ req }
        )[0];

        System.assertEquals(0, res.sourceCount);
        System.assertEquals('', res.results);
    }

    @IsTest
    static void formatNumbersSourcesInRankOrderWithLinks() {
        PacificHavenKnowledgeSearch.Article first = article('id1', 'Pets', 'php-pets', new List<String>{ 'Pets', 'Dogs under 45 lb are allowed.' });
        PacificHavenKnowledgeSearch.Article second = article('id2', 'Parking', 'php-parking', new List<String>{ 'One space per apartment.' });

        PacificHavenKnowledgeSearch.Result res = PacificHavenKnowledgeSearch.format(
            new List<String>{ 'id2', 'id1', 'missing' },
            new Map<String, PacificHavenKnowledgeSearch.Article>{ 'id1' => first, 'id2' => second }
        );

        System.assertEquals(2, res.sourceCount);
        System.assert(res.results.startsWith('SOURCE 1: Parking'), res.results);
        System.assert(res.results.contains('SOURCE 2: Pets'), res.results);
        System.assert(res.sourceLinks.contains('[1] [Parking](' + PacificHavenKnowledgeSearch.ARTICLE_BASE_URL + 'php-parking)'), res.sourceLinks);
        System.assert(res.sourceLinks.contains('[2] [Pets](' + PacificHavenKnowledgeSearch.ARTICLE_BASE_URL + 'php-pets)'), res.sourceLinks);
    }

    @IsTest
    static void formatTruncatesLongArticleText() {
        List<String> lines = new List<String>();
        for (Integer i = 0; i < 400; i++) {
            lines.add('Line number ' + i + ' of a very long article.');
        }
        PacificHavenKnowledgeSearch.Result res = PacificHavenKnowledgeSearch.format(
            new List<String>{ 'id1' },
            new Map<String, PacificHavenKnowledgeSearch.Article>{ 'id1' => article('id1', 'Long', 'php-long', lines) }
        );
        Integer header = ('SOURCE 1: Long\nLINK: ' + PacificHavenKnowledgeSearch.ARTICLE_BASE_URL + 'php-long\n').length();
        System.assertEquals(header + PacificHavenKnowledgeSearch.MAX_CHARS_PER_ARTICLE, res.results.length());
    }

    @IsTest
    static void sqlHelpersEscapeInput() {
        System.assertEquals('what\'\'s the fee', PacificHavenKnowledgeSearch.sqlLiteral('what\'s the fee'));
        // Anything that is not an id character is stripped, so a quote cannot break out of the list.
        System.assertEquals(
            '\'ka0AB12\',\'ka0CD34OR11\'',
            PacificHavenKnowledgeSearch.inList(new List<String>{ 'ka0AB12', 'ka0CD34\' OR 1=1' })
        );
    }

    private static PacificHavenKnowledgeSearch.Article article(String id, String title, String urlName, List<String> lines) {
        PacificHavenKnowledgeSearch.Article a = new PacificHavenKnowledgeSearch.Article();
        a.id = id;
        a.title = title;
        a.url = PacificHavenKnowledgeSearch.ARTICLE_BASE_URL + urlName;
        a.lines = lines;
        return a;
    }
}
