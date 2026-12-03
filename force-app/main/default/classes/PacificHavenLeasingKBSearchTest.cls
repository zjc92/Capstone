@IsTest
private class PacificHavenLeasingKBSearchTest {
    private static final String CONDUCT = '1JD000000000001/02_conduct_noise_smoking_guests.txt';
    private static final String ARTICLE_ID = 'ka0000000000001AAA';

    private static void mockHandbook() {
        PacificHavenSupportKBSearch.mockSqlResponses = new List<List<Object>>{
            new List<Object>{ new List<Object>{ CONDUCT, 1.0 } },
            new List<Object>{ new List<Object>{ CONDUCT, '# Article 1: Conduct Document: Handbook\nWeekends: 11:00 PM to 8:00 AM' } }
        };
    }

    private static void mockArticles() {
        PacificHavenKnowledgeSearch.mockSqlResponses = new List<List<Object>>{
            new List<Object>{ new List<Object>{ ARTICLE_ID, 0.9 } },
            new List<Object>{ new List<Object>{ ARTICLE_ID, 'Tailgating, lost fobs, and camera footage', 'php-access-and-security' } },
            new List<Object>{ new List<Object>{ ARTICLE_ID, 'A lost key fob costs $75 to replace.' } }
        };
    }

    private static PacificHavenLeasingKBSearch.Result run(String q) {
        PacificHavenLeasingKBSearch.Request req = new PacificHavenLeasingKBSearch.Request();
        req.searchText = q;
        return PacificHavenLeasingKBSearch.search(new List<PacificHavenLeasingKBSearch.Request>{ req })[0];
    }

    @IsTest
    static void mergesHandbookThenArticlesWithClickableLinks() {
        mockHandbook();
        mockArticles();
        Test.startTest();
        PacificHavenLeasingKBSearch.Result res = run('lost key fob');
        Test.stopTest();

        System.assertEquals(2, res.sourceCount, res.results);
        System.assert(res.results.startsWith('SOURCE 1: Article 1: Conduct'), res.results);
        System.assert(res.results.contains('SOURCE 2: Tailgating, lost fobs, and camera footage'), res.results);
        System.assert(res.results.contains('LINK: [Tailgating, lost fobs, and camera footage]('), res.results);
        System.assert(res.results.contains('LINK: [Article 1: Conduct (handbook page 2)]('), res.results);
        System.assert(res.sourceLinks.contains('[1] [Article 1: Conduct (handbook page 2)]('), res.sourceLinks);
        System.assert(res.sourceLinks.contains('[2] [Tailgating, lost fobs, and camera footage](')
            && res.sourceLinks.contains('php-access-and-security'), res.sourceLinks);
    }

    @IsTest
    static void articlesOnlyStartAtOne() {
        PacificHavenSupportKBSearch.mockSqlResponses = new List<List<Object>>{ new List<Object>() };
        mockArticles();
        PacificHavenLeasingKBSearch.Result res = run('camera footage');
        System.assertEquals(1, res.sourceCount);
        System.assert(res.results.startsWith('SOURCE 1: Tailgating'), res.results);
        System.assert(res.sourceLinks.startsWith('[1] [Tailgating'), res.sourceLinks);
    }

    @IsTest
    static void blankQuestionReturnsNothing() {
        PacificHavenLeasingKBSearch.Result res = run(' ');
        System.assertEquals(0, res.sourceCount);
        System.assertEquals('', res.results);
        System.assertEquals('', res.sourceLinks);
    }

    @IsTest
    static void helpers() {
        System.assertEquals(new List<String>{ '[A](u1)', '[B](u2)' },
            PacificHavenLeasingKBSearch.stripNumbers('[3] [A](u1)\n\n[4] [B](u2)'));
        System.assertEquals(0, PacificHavenLeasingKBSearch.stripNumbers('').size());
        String r = PacificHavenLeasingKBSearch.renumberArticles(
            'SOURCE 1: A\nLINK: u1\ntext\n\nSOURCE 2: B\nLINK: u2', 3, new List<String>{ '[A](u1)' });
        System.assert(r.contains('SOURCE 4: A\nLINK: [A](u1)'), r);
        System.assert(r.contains('SOURCE 5: B\nLINK: u2'), r);
    }
}