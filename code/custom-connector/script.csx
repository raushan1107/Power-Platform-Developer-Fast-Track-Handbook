// Contoso Asset Risk API · optional custom code (C# script) for the custom connector.
// Paste into the connector wizard's "Code" tab, or pass with: pac connector create --script-file script.csx
//
// Platform rules at time of writing (verify in Learn): one Script class deriving from ScriptBase,
// a limited set of namespaces, must finish within 5 seconds, file under 1 MB. Keep it to light
// request/response shaping. Real logic belongs in the API (the Azure Function).
//
// What this does:
//   1. Adds an x-correlation-id header if the caller did not send one (end-to-end tracing).
//   2. For GetAssetRisk, adds "riskColour" (hex) so canvas apps can colour a badge without a Switch().
using System;
using System.Net;
using System.Net.Http;
using System.Threading.Tasks;
using Newtonsoft.Json.Linq;

public class Script : ScriptBase
{
    public override async Task<HttpResponseMessage> ExecuteAsync()
    {
        if (!this.Context.Request.Headers.Contains("x-correlation-id"))
        {
            this.Context.Request.Headers.Add("x-correlation-id", Guid.NewGuid().ToString());
        }

        HttpResponseMessage response = await this.Context
            .SendAsync(this.Context.Request, this.CancellationToken)
            .ConfigureAwait(false);

        if (this.Context.OperationId == "GetAssetRisk" && response.IsSuccessStatusCode)
        {
            string body = await response.Content.ReadAsStringAsync().ConfigureAwait(false);
            JObject json = JObject.Parse(body);

            string band = (string)json["riskBand"] ?? "Low";
            string colour;
            switch (band)
            {
                case "Critical": colour = "#B42318"; break;
                case "High": colour = "#A15C00"; break;
                case "Medium": colour = "#1F5FA8"; break;
                default: colour = "#0F7B6C"; break;
            }
            json["riskColour"] = colour;

            response.Content = CreateJsonContent(json.ToString());
        }

        return response;
    }
}
