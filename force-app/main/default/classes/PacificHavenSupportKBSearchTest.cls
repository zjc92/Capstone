@IsTest
private class PacificHavenSupportKBSearchTest {
    private static final String CONDUCT = '1JD000000000001/02_conduct_noise_smoking_guests.txt';
    private static final String FINES = '1JD000000000001/10_fine_schedule.txt';

    @IsTest
    static void returnsNumberedSectionsInRankOrder() {
        PacificHavenSupportKBSearch.mockSqlResponses = new List<List<Object>>{
            // ranked chunks (conduct twice, then fines)
            new List<Object>{
                new List<Object>{ CONDUCT, 1.0 },
                new List<Object>{ CONDUCT, 0.9 },
                new List<Object>{ FINES, 0.6 }
            },
            // section text
            new List<Object>{
                new List<Object>{ CONDUCT, '# Article 1: Conduct Document: Handbook\nWeekends: 11:00 PM to 8:00 AM' },
                new List<Object>{ FINES, '# Appendix A: Fine Schedule Document: Handbook\nNoise Violation: $100' }
            }
        };
        PacificHavenSupportKBSearch.Request req = new PacificHavenSupportKBSearch.Request();
        req.searchText = 'What are the quiet hours on weekends?';

        Test.startTest();
        List<PacificHavenSupportKBSearch.Result> out =
            PacificHavenSupportKBSearch.search(new List<PacificHavenSupportKBSearch.Request>{ req });
        Test.stopTest();

        System.assertEquals(2, out[0].sourceCount);
        System.assert(out[0].results.startsWith('SOURCE 1: Article 1: Conduct'), out[0].results);
        System.assert(out[0].results.contains('SOURCE 2: Appendix A: Fine Schedule'), out[0].results);
        System.assert(out[0].results.contains('11:00 PM to 8:00 AM'));
        System.assert(out[0].sourceLinks.startsWith('[1] [Article 1: Conduct (handbook page 2)](' + PacificHavenSupportKBSearch.HANDBOOK_URL + ')'), out[0].sourceLinks);
        System.assert(out[0].sourceLinks.contains('[2] [Appendix A: Fine Schedule (handbook page 6)]'), out[0].sourceLinks);
        System.assert(out[0].results.contains('LINK: [Article 1: Conduct (handbook page 2)]'), out[0].results);
    }

    @IsTest
    static void blankQuestionReturnsNothing() {
        PacificHavenSupportKBSearch.Request req = new PacificHavenSupportKBSearch.Request();
        req.searchText = '  ';
        List<PacificHavenSupportKBSearch.Result> out =
            PacificHavenSupportKBSearch.search(new List<PacificHavenSupportKBSearch.Request>{ req });
        System.assertEquals(0, out[0].sourceCount);
        System.assertEquals('', out[0].results);
        System.assertEquals('', out[0].sourceLinks);
    }

    @IsTest
    static void noMatchesReturnsNothing() {
        PacificHavenSupportKBSearch.mockSqlResponses = new List<List<Object>>{ new List<Object>() };
        PacificHavenSupportKBSearch.Request req = new PacificHavenSupportKBSearch.Request();
        req.searchText = 'unrelated';
        List<PacificHavenSupportKBSearch.Result> out =
            PacificHavenSupportKBSearch.search(new List<PacificHavenSupportKBSearch.Request>{ req });
        System.assertEquals(0, out[0].sourceCount);
    }

    @IsTest
    static void helpersEscapeAndFallBack() {
        System.assertEquals('it\'\'s', PacificHavenSupportKBSearch.sqlLiteral('it\'s'));
        System.assertEquals('\'1JD/a_b.txt\'', PacificHavenSupportKBSearch.inList(new List<String>{ '1JD/a_b.txt\'' }));
        System.assertEquals('08_oregon_addendum',
            PacificHavenSupportKBSearch.sectionTitle('1JD/08_oregon_addendum.txt', 'no header here'));
        PacificHavenSupportKBSearch.Result r = PacificHavenSupportKBSearch.format(
            new List<String>{ 'x' }, new Map<String, List<String>>{ 'x' => new List<String>{ 'Pet Rent: &quot;$35&quot;' } });
        System.assert(r.results.contains('"$35"'));
        System.assert(PacificHavenSupportKBSearch.sourceLink('1JD/99_unknown.txt', 'Other [x]').startsWith('[Other (x)]('));
    }
}