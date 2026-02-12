export interface Config {
  apiKey: string;
  baseUrl: string;
}

export function loadConfig(): Config {
  const apiKey = process.env.FINNHUB_API_KEY;
  if (!apiKey) {
    throw new Error("FINNHUB_API_KEY environment variable is required");
  }
  return {
    apiKey,
    baseUrl: "https://finnhub.io/api/v1",
  };
}
