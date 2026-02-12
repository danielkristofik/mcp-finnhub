import type { Config } from "../config.js";
import type {
  EarningsEvent,
  EarningsCalendarResponse,
  EconomicEvent,
  EconomicCalendarResponse,
  CompanyNews,
  Quote,
  QuoteRaw,
} from "../types.js";
import { RateLimiter } from "./rate-limiter.js";

export class FinnhubClient {
  private readonly apiKey: string;
  private readonly baseUrl: string;
  private readonly limiter: RateLimiter;

  constructor(config: Config) {
    this.apiKey = config.apiKey;
    this.baseUrl = config.baseUrl;
    this.limiter = new RateLimiter(30, 1000); // 30 req/s
  }

  private async request<T>(path: string, params: Record<string, string> = {}): Promise<T> {
    await this.limiter.acquire();

    const url = new URL(`${this.baseUrl}${path}`);
    for (const [key, value] of Object.entries(params)) {
      if (value !== undefined && value !== "") {
        url.searchParams.set(key, value);
      }
    }

    const response = await fetch(url.toString(), {
      headers: { "X-Finnhub-Token": this.apiKey },
    });

    if (response.status === 429) {
      // Rate limited – wait and retry once
      await new Promise((resolve) => setTimeout(resolve, 1000));
      await this.limiter.acquire();
      const retry = await fetch(url.toString(), {
        headers: { "X-Finnhub-Token": this.apiKey },
      });
      if (!retry.ok) {
        throw new Error(`Finnhub API error: ${retry.status} ${retry.statusText}`);
      }
      return retry.json() as Promise<T>;
    }

    if (!response.ok) {
      throw new Error(`Finnhub API error: ${response.status} ${response.statusText}`);
    }

    return response.json() as Promise<T>;
  }

  async getEarningsCalendar(opts: {
    from?: string;
    to?: string;
    symbol?: string;
    international?: boolean;
  } = {}): Promise<EarningsEvent[]> {
    const params: Record<string, string> = {};
    if (opts.from) params.from = opts.from;
    if (opts.to) params.to = opts.to;
    if (opts.symbol) params.symbol = opts.symbol;
    if (opts.international) params.international = "true";

    // Default to current week if no dates provided
    if (!opts.from && !opts.to) {
      const { from, to } = getCurrentWeekRange();
      params.from = from;
      params.to = to;
    }

    const data = await this.request<EarningsCalendarResponse>("/calendar/earnings", params);
    return data.earningsCalendar ?? [];
  }

  async getEconomicCalendar(opts: {
    from?: string;
    to?: string;
    country?: string;
  } = {}): Promise<EconomicEvent[]> {
    const params: Record<string, string> = {};
    if (opts.from) params.from = opts.from;
    if (opts.to) params.to = opts.to;
    if (opts.country) params.country = opts.country;

    if (!opts.from && !opts.to) {
      const { from, to } = getCurrentWeekRange();
      params.from = from;
      params.to = to;
    }

    const data = await this.request<EconomicCalendarResponse>("/calendar/economic", params);
    return data.economicCalendar ?? [];
  }

  async getCompanyNews(symbol: string, opts: {
    from?: string;
    to?: string;
  } = {}): Promise<CompanyNews[]> {
    const params: Record<string, string> = { symbol };
    if (opts.from) params.from = opts.from;
    if (opts.to) params.to = opts.to;

    // Default to last 7 days
    if (!opts.from && !opts.to) {
      const to = new Date();
      const from = new Date();
      from.setDate(from.getDate() - 7);
      params.from = formatDate(from);
      params.to = formatDate(to);
    }

    return this.request<CompanyNews[]>("/company-news", params);
  }

  async getQuote(symbol: string): Promise<Quote> {
    const raw = await this.request<QuoteRaw>("/quote", { symbol });
    return {
      symbol,
      price: raw.c,
      change: raw.d,
      changePercent: raw.dp,
      high: raw.h,
      low: raw.l,
      open: raw.o,
      previousClose: raw.pc,
    };
  }
}

function getCurrentWeekRange(): { from: string; to: string } {
  const now = new Date();
  const day = now.getDay();
  const monday = new Date(now);
  monday.setDate(now.getDate() - ((day + 6) % 7));
  const friday = new Date(monday);
  friday.setDate(monday.getDate() + 4);
  return { from: formatDate(monday), to: formatDate(friday) };
}

function formatDate(d: Date): string {
  return d.toISOString().split("T")[0];
}
