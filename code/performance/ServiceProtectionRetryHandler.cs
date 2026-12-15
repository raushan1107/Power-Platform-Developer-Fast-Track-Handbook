// Contoso Utilities · AWOM
// DelegatingHandler that retries Dataverse Web API calls rejected by service protection limits
// (HTTP 429 Too Many Requests), waiting exactly as long as the server's Retry-After header says.
//
// Usage (Azure Functions isolated worker, Program.cs):
//   services.AddTransient<ServiceProtectionRetryHandler>();
//   services.AddHttpClient("dataverse", c => c.BaseAddress = new Uri(dataverseUrl + "/api/data/v9.2/"))
//           .AddHttpMessageHandler<ServiceProtectionRetryHandler>();
//
// Notes
// - Dataverse limits are per user per web server over a 5-minute sliding window:
//   6,000 requests, 20 minutes combined execution time, 52 concurrent requests.
// - Retry only idempotent operations (GET, PATCH upsert by alternate key, DELETE). For POST creates,
//   use an alternate key + PATCH (upsert) or check for existence before retrying.
// - If you use Microsoft.PowerPlatform.Dataverse.Client.ServiceClient you do NOT need this:
//   ServiceClient retries service protection faults itself (MaxRetryCount / RetryPauseTime).

using System;
using System.Net;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;

namespace Contoso.AWOM.Integration.Http
{
    public sealed class ServiceProtectionRetryHandler : DelegatingHandler
    {
        private readonly int _maxRetries;
        private readonly TimeSpan _maxDelay;

        public ServiceProtectionRetryHandler() : this(maxRetries: 5, maxDelay: TimeSpan.FromMinutes(5)) { }

        public ServiceProtectionRetryHandler(int maxRetries, TimeSpan maxDelay)
        {
            _maxRetries = maxRetries;
            _maxDelay = maxDelay;
        }

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            // Buffer the body once so it can be re-sent on every attempt.
            var buffered = await BufferAsync(request).ConfigureAwait(false);

            for (var attempt = 0; ; attempt++)
            {
                using var attemptRequest = Clone(request, buffered);
                var response = await base.SendAsync(attemptRequest, ct).ConfigureAwait(false);

                if (response.StatusCode != HttpStatusCode.TooManyRequests || attempt >= _maxRetries)
                {
                    return response;
                }

                var delay = GetRetryAfter(response) ?? TimeSpan.FromSeconds(Math.Pow(2, attempt));
                if (delay > _maxDelay)
                {
                    delay = _maxDelay;
                }

                response.Dispose();
                await Task.Delay(delay, ct).ConfigureAwait(false);
            }
        }

        private static TimeSpan? GetRetryAfter(HttpResponseMessage response)
        {
            var retryAfter = response.Headers.RetryAfter;
            if (retryAfter == null)
            {
                return null;
            }

            if (retryAfter.Delta.HasValue)
            {
                return retryAfter.Delta.Value;
            }

            if (retryAfter.Date.HasValue)
            {
                var wait = retryAfter.Date.Value - DateTimeOffset.UtcNow;
                return wait > TimeSpan.Zero ? wait : TimeSpan.Zero;
            }

            return null;
        }

        private static async Task<byte[]?> BufferAsync(HttpRequestMessage request)
        {
            if (request.Content == null)
            {
                return null;
            }

            return await request.Content.ReadAsByteArrayAsync().ConfigureAwait(false);
        }

        private static HttpRequestMessage Clone(HttpRequestMessage original, byte[]? body)
        {
            var clone = new HttpRequestMessage(original.Method, original.RequestUri)
            {
                Version = original.Version
            };

            foreach (var header in original.Headers)
            {
                clone.Headers.TryAddWithoutValidation(header.Key, header.Value);
            }

            if (body != null)
            {
                var content = new ByteArrayContent(body);
                if (original.Content != null)
                {
                    foreach (var header in original.Content.Headers)
                    {
                        content.Headers.TryAddWithoutValidation(header.Key, header.Value);
                    }
                }

                clone.Content = content;
            }

            foreach (var option in original.Options)
            {
                clone.Options.Set(new HttpRequestOptionsKey<object?>(option.Key), option.Value);
            }

            return clone;
        }
    }
}
