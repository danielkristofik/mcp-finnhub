import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { z } from "zod";
import { FinnhubClient } from "./services/finnhub-client.js";
import { loadConfig } from "./config.js";

export function createServer(): McpServer {
  const config = loadConfig();
  const client = new FinnhubClient(config);

  const server = new McpServer({
    name: "finnhub",
    version: "1.0.0",
  });

  // --- Tools ---

  server.tool(
    "get_earnings_calendar",
    "Get earnings release dates, EPS estimates and actuals from Finnhub",
    {
      from: z.string().optional().describe("Start date (YYYY-MM-DD). Defaults to current week"),
      to: z.string().optional().describe("End date (YYYY-MM-DD). Defaults to current week"),
      symbol: z.string().optional().describe("Filter by stock symbol (e.g. AAPL)"),
      international: z.boolean().optional().describe("Include international markets (default false)"),
    },
    async ({ from, to, symbol, international }) => {
      try {
        const events = await client.getEarningsCalendar({ from, to, symbol, international });
        return {
          content: [{ type: "text" as const, text: JSON.stringify(events, null, 2) }],
        };
      } catch (err) {
        return {
          content: [{ type: "text" as const, text: `Error: ${(err as Error).message}` }],
          isError: true,
        };
      }
    }
  );

  server.tool(
    "get_economic_calendar",
    "Get economic events calendar (CPI, PPI, FOMC, NFP, GDP, etc.) from Finnhub",
    {
      from: z.string().optional().describe("Start date (YYYY-MM-DD). Defaults to current week"),
      to: z.string().optional().describe("End date (YYYY-MM-DD). Defaults to current week"),
      country: z.string().optional().describe("Filter by country code (e.g. US, EU, GB)"),
    },
    async ({ from, to, country }) => {
      try {
        const events = await client.getEconomicCalendar({ from, to, country });
        return {
          content: [{ type: "text" as const, text: JSON.stringify(events, null, 2) }],
        };
      } catch (err) {
        return {
          content: [{ type: "text" as const, text: `Error: ${(err as Error).message}` }],
          isError: true,
        };
      }
    }
  );

  server.tool(
    "get_company_news",
    "Get company news and corporate events for a stock symbol from Finnhub",
    {
      symbol: z.string().describe("Stock symbol (e.g. AAPL, MSFT, TSLA)"),
      from: z.string().optional().describe("Start date (YYYY-MM-DD). Defaults to last 7 days"),
      to: z.string().optional().describe("End date (YYYY-MM-DD). Defaults to today"),
    },
    async ({ symbol, from, to }) => {
      try {
        const news = await client.getCompanyNews(symbol, { from, to });
        return {
          content: [{ type: "text" as const, text: JSON.stringify(news, null, 2) }],
        };
      } catch (err) {
        return {
          content: [{ type: "text" as const, text: `Error: ${(err as Error).message}` }],
          isError: true,
        };
      }
    }
  );

  server.tool(
    "get_quote",
    "Get real-time stock quote (price, change, high, low, open, previous close) from Finnhub",
    {
      symbol: z.string().describe("Stock symbol (e.g. AAPL, MSFT, TSLA)"),
    },
    async ({ symbol }) => {
      try {
        const quote = await client.getQuote(symbol);
        return {
          content: [{ type: "text" as const, text: JSON.stringify(quote, null, 2) }],
        };
      } catch (err) {
        return {
          content: [{ type: "text" as const, text: `Error: ${(err as Error).message}` }],
          isError: true,
        };
      }
    }
  );

  // --- Resources ---

  server.resource(
    "earnings_this_week",
    "finnhub://earnings/week",
    { description: "This week's earnings calendar" },
    async () => {
      const events = await client.getEarningsCalendar();
      return {
        contents: [
          {
            uri: "finnhub://earnings/week",
            mimeType: "application/json",
            text: JSON.stringify(events, null, 2),
          },
        ],
      };
    }
  );

  server.resource(
    "economic_this_week",
    "finnhub://economic/week",
    { description: "This week's economic events calendar" },
    async () => {
      const events = await client.getEconomicCalendar();
      return {
        contents: [
          {
            uri: "finnhub://economic/week",
            mimeType: "application/json",
            text: JSON.stringify(events, null, 2),
          },
        ],
      };
    }
  );

  return server;
}
