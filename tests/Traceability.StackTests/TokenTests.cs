using System.Net;
using System.Text.Json;

namespace Traceability.StackTests;

// R99-OUTILS: the content of a real token and the two kinds of refusal, with a real Keycloak.
public sealed class TokenTests
{
    [StackFact]
    public async Task R99_01_a_reader_token_has_the_expected_content()
    {
        var login = await Keycloak.LoginAsync("reader-test");
        Assert.Equal(HttpStatusCode.OK, login.Status);
        Assert.Equal("Bearer", login.TokenType);
        Assert.Equal(300, login.ExpiresIn);

        var claims = login.Claims();
        var roles = claims.GetProperty("realm_access").GetProperty("roles")
            .EnumerateArray().Select(r => r.GetString()).ToList();
        Assert.Contains("reader", roles);
        Assert.Equal("reader-test", claims.GetProperty("preferred_username").GetString());
    }

    // The demo stack already has farms, so the list is not empty as it was on the acceptance base:
    // the scenario checks the answer (200 and a list), not its size.
    [StackFact]
    public async Task R99_02_a_list_an_unknown_batch_and_no_token()
    {
        var reader = await Keycloak.LoginOkAsync("reader-test");

        var farms = await StackApi.GetAsync("/farms", reader);
        Assert.Equal(HttpStatusCode.OK, farms.Status);
        Assert.Equal(JsonValueKind.Array, farms.Json.GetProperty("items").ValueKind);

        var unknown = await StackApi.GetAsync("/batches/NOPE-1", reader);
        Assert.Equal(HttpStatusCode.NotFound, unknown.Status);
        Assert.Equal(50100, unknown.Json.GetProperty("errorCode").GetInt32());

        var noToken = await StackApi.GetAsync("/batches/NOPE-1", null);
        Assert.Equal(HttpStatusCode.Unauthorized, noToken.Status);
    }
}
