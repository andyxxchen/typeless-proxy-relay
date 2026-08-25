#!/usr/bin/env pwsh
# Windows-native TCP relay: local :443 -> proxy-dmz.intel.com:912 -> api.typeless.com:443
# Drop-in replacement for proxy_relay.py - no WSL or Python required.

param(
    [string]$ListenHost = "0.0.0.0",
    [int]   $ListenPort = 443,
    [string]$ProxyHost  = "proxy-dmz.intel.com",
    [int]   $ProxyPort  = 912,
    [string]$TargetHost = "api.typeless.com",
    [int]   $TargetPort = 443
)

Add-Type -TypeDefinition @"
using System;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading;
using System.Collections.Generic;

public static class ProxyRelay {

    static void Relay(NetworkStream src, NetworkStream dst, TcpClient dstClient) {
        try {
            byte[] buf = new byte[65536];
            int n;
            while ((n = src.Read(buf, 0, buf.Length)) > 0)
                dst.Write(buf, 0, n);
        } catch {}
        try { dstClient.Client.Shutdown(SocketShutdown.Send); } catch {}
    }

    static void HandleClient(object state) {
        object[] args     = (object[])state;
        TcpClient client  = (TcpClient)args[0];
        string proxyHost  = (string)args[1];
        int    proxyPort  = (int)   args[2];
        string targetHost = (string)args[3];
        int    targetPort = (int)   args[4];

        string addr = client.Client.RemoteEndPoint.ToString();
        Console.WriteLine("[+] New connection from " + addr);

        TcpClient proxy;
        try {
            proxy = new TcpClient();
            proxy.Connect(proxyHost, proxyPort);
        } catch (Exception e) {
            Console.WriteLine("[!] Failed to connect to proxy: " + e.Message);
            client.Close();
            return;
        }

        NetworkStream clientStream = client.GetStream();
        NetworkStream proxyStream  = proxy.GetStream();

        string connectReq = string.Format(
            "CONNECT {0}:{1} HTTP/1.1\r\nHost: {0}:{1}\r\nProxy-Connection: Keep-Alive\r\n\r\n",
            targetHost, targetPort);
        byte[] reqBytes = Encoding.ASCII.GetBytes(connectReq);
        proxyStream.Write(reqBytes, 0, reqBytes.Length);

        // Read until \r\n\r\n
        var response = new List<byte>();
        byte[] buf = new byte[4096];
        proxyStream.ReadTimeout = 10000;
        try {
            while (true) {
                int n = proxyStream.Read(buf, 0, buf.Length);
                if (n == 0) break;
                for (int i = 0; i < n; i++) response.Add(buf[i]);
                if (Encoding.ASCII.GetString(response.ToArray()).Contains("\r\n\r\n")) break;
            }
        } catch {
            Console.WriteLine("[!] Timed out waiting for CONNECT response");
            client.Close(); proxy.Close();
            return;
        }
        proxyStream.ReadTimeout = Timeout.Infinite;

        string responseStr = Encoding.ASCII.GetString(response.ToArray());
        string statusLine  = responseStr.Split(new string[]{"\r\n"}, StringSplitOptions.None)[0];
        Console.WriteLine("[i] Proxy CONNECT response: " + statusLine);

        if (!statusLine.Contains(" 200 ")) {
            Console.WriteLine("[!] Proxy refused CONNECT: " + statusLine);
            client.Close(); proxy.Close();
            return;
        }

        Thread t1 = new Thread(() => Relay(clientStream, proxyStream, proxy))   { IsBackground = true };
        Thread t2 = new Thread(() => Relay(proxyStream, clientStream, client)) { IsBackground = true };
        t1.Start(); t2.Start();
        t1.Join();  t2.Join();
        client.Close(); proxy.Close();
        Console.WriteLine("[-] Connection from " + addr + " closed");
    }

    public static void Run(string listenHost, int listenPort,
                           string proxyHost,  int proxyPort,
                           string targetHost, int targetPort) {
        IPAddress ip = IPAddress.Parse(listenHost);
        var listener = new TcpListener(ip, listenPort);
        try {
            listener.Start(20);
        } catch (SocketException e) {
            if (e.SocketErrorCode == SocketError.AddressAlreadyInUse) {
                Console.WriteLine("[i] Port " + listenPort + " already in use - relay likely already running. Exiting.");
                return;
            }
            throw;
        }
        Console.WriteLine(string.Format(
            "[*] Relay listening on {0}:{1} -> (via proxy {2}:{3}) -> {4}:{5}",
            listenHost, listenPort, proxyHost, proxyPort, targetHost, targetPort));
        while (true) {
            TcpClient client = listener.AcceptTcpClient();
            object[] args = new object[]{ client, proxyHost, proxyPort, targetHost, targetPort };
            ThreadPool.QueueUserWorkItem(HandleClient, args);
        }
    }
}
"@

[ProxyRelay]::Run($ListenHost, $ListenPort, $ProxyHost, $ProxyPort, $TargetHost, $TargetPort)
