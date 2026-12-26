// PathRelay binds one ephemeral loopback listener per HTTP rule.
// It never accepts an upstream address from the HTTP request.
package main

import (
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"net/http/httputil"
	"net/url"
	"os"
	"sort"
	"strings"
	"time"
)

type Route struct {
	Target string
	Paths  []string
}

func handler(r Route) http.Handler {
	sort.Slice(r.Paths, func(i, j int) bool { return len(r.Paths[i]) > len(r.Paths[j]) })
	transport := http.DefaultTransport.(*http.Transport).Clone()
	transport.Proxy = nil
	proxy := &httputil.ReverseProxy{Transport: transport, Rewrite: func(pr *httputil.ProxyRequest) {
		pr.Out.URL.Scheme = "http"
		pr.Out.URL.Host = r.Target
		pr.Out.Host = pr.In.Host
		pr.Out.URL.RawQuery = pr.In.URL.RawQuery
		for _, k := range []string{"X-Forwarded-For", "X-Forwarded-Host", "X-Forwarded-Proto"} {
			if v := pr.In.Header.Values(k); len(v) > 0 {
				pr.Out.Header[k] = v
			}
		}
	}}
	return http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		path := req.URL.EscapedPath()
		for _, prefix := range r.Paths {
			prefix = strings.TrimSuffix(prefix, "/")
			if path != prefix && !strings.HasPrefix(path, prefix+"/") {
				continue
			}
			rest := strings.TrimPrefix(path, prefix)
			if rest == "" {
				rest = "/"
			}
			decoded, err := url.PathUnescape(rest)
			if err != nil {
				http.Error(w, "Bad path", 400)
				return
			}
			req.URL.Path = decoded
			req.URL.RawPath = rest
			proxy.ServeHTTP(w, req)
			return
		}
		http.NotFound(w, req)
	})
}
func main() {
	var routes []Route
	if err := json.NewDecoder(os.Stdin).Decode(&routes); err != nil {
		log.Fatal(err)
	}
	ports := []int{}
	for _, r := range routes {
		l, err := net.Listen("tcp4", "127.0.0.1:0")
		if err != nil {
			log.Fatal(err)
		}
		ports = append(ports, l.Addr().(*net.TCPAddr).Port)
		srv := &http.Server{Handler: handler(r), ReadHeaderTimeout: 10 * time.Second, IdleTimeout: 90 * time.Second}
		go func() { log.Fatal(srv.Serve(l)) }()
	}
	data, _ := json.Marshal(ports)
	fmt.Println(string(data))
	os.Stdout.Close()
	io.Copy(io.Discard, os.Stdin)
}
