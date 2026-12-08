import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;

/** claims-client: calls the claims API over HTTPS every 5 seconds and logs the result. */
public class ClaimsClient {
    public static void main(String[] args) throws Exception {
        String url = args.length > 0 ? args[0] : "https://claims.internal:8443/health";
        DateTimeFormatter f = DateTimeFormatter.ofPattern("HH:mm:ss");
        System.out.println("claims-client calling " + url + " every 5s, truststore="
                + System.getProperty("javax.net.ssl.trustStore", "<JDK default cacerts>"));
        while (true) {
            String now = LocalTime.now().format(f);
            try {
                HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(3)).build();
                HttpResponse<String> r = http.send(HttpRequest.newBuilder(URI.create(url)).timeout(Duration.ofSeconds(5)).build(),
                        HttpResponse.BodyHandlers.ofString());
                System.out.println(now + " OK " + r.statusCode() + " " + r.body().trim());
            } catch (Exception e) {
                Throwable root = e;
                StringBuilder chain = new StringBuilder(e.getClass().getName() + ": " + e.getMessage());
                while (root.getCause() != null && root.getCause() != root) {
                    root = root.getCause();
                    if (root.getMessage() != null && !chain.toString().contains(root.getMessage()))
                        chain.append("\n    caused by ").append(root.getClass().getName()).append(": ").append(root.getMessage());
                }
                System.out.println(now + " ERROR " + chain);
            }
            Thread.sleep(5000);
        }
    }
}
