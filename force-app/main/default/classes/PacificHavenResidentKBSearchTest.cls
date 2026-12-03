@IsTest
private class PacificHavenResidentKBSearchTest {
    private static final String RES_ID = 'ka0000000000002AAA';
    private static final String PUBLIC_ID = 'ka0000000000003AAA';

    private static PacificHavenResidentKBSearch.Result run(String q) {
        PacificHavenResidentKBSearch.Request req = new PacificHavenResidentKBSearch.Request();
        req.searchText = q;
        return PacificHavenResidentKBSearch.search(new List<PacificHavenResidentKBSearch.Request>{ req })[0];
    }

    @IsTest
    static void returnsOnlyResidentArticlesWithLinks() {
        PacificHavenKnowledgeSearch.mockSqlResponses = new List<List<Object>>{
            // ranked chunks: a public article ranks first, the resident article second
            new List<Object>{ new List<Object>{ PUBLIC_ID, 0.95 }, new List<Object>{ RES_ID, 0.9 } },
            // article rows: the public one is dropped by the php-resident- prefix
            new List<Object>{
                new List<Object>{ PUBLIC_ID, 'Leaving the building in a fire', 'php-emergency-evacuation' },
                new List<Object>{ RES_ID, 'Reporting a dripping faucet or other routine repair', 'php-resident-routine-repair' }
            },
            // chunk text
            new List<Object>{ new List<Object>{ RES_ID, 'A dripping faucet is routine maintenance.' } }
        };
        Test.startTest();
        PacificHavenResidentKBSearch.Result res = run('My faucet is dripping');
        Test.stopTest();

        System.assertEquals(1, res.article_count, res.articles);
        System.assert(res.articles.startsWith('Article: Reporting a dripping faucet or other routine repair'), res.articles);
        System.assert(res.articles.contains('Link: [Reporting a dripping faucet or other routine repair]('), res.articles);
        System.assert(res.articles.contains('/s/article/php-resident-routine-repair)'), res.articles);
        System.assert(!res.articles.contains('php-emergency-evacuation'), res.articles);
        System.assert(res.articles.contains('A dripping faucet is routine maintenance.'), res.articles);
    }

    @IsTest
    static void blankOrNoMatchReturnsEmpty() {
        System.assertEquals('', run('  ').articles);
        PacificHavenKnowledgeSearch.mockSqlResponses = new List<List<Object>>{ new List<Object>() };
        PacificHavenResidentKBSearch.Result res = run('unrelated');
        System.assertEquals(0, res.article_count);
        System.assertEquals('', res.articles);
    }

    @IsTest
    static void layoutConversion() {
        String out = PacificHavenResidentKBSearch.toArticleLayout(
            'SOURCE 1: A\nLINK: u1\ntext a\n\nSOURCE 2: B\nLINK: u2\ntext b',
            '[1] [A](u1)\n[2] [B](u2)');
        System.assertEquals('Article: A\nLink: [A](u1)\ntext a\n\nArticle: B\nLink: [B](u2)\ntext b', out);
        System.assert(PacificHavenResidentKBSearch.toArticleLayout('SOURCE 1: C\nLINK: u3', '').contains('Link: u3'));
    }
}