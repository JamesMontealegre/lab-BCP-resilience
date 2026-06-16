package com.bcp.lab.sync.config;

import io.lettuce.core.ClientOptions;
import io.lettuce.core.SocketOptions;
import org.springframework.boot.autoconfigure.data.redis.LettuceClientConfigurationBuilderCustomizer;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

import java.time.Duration;

@Configuration
public class RedisSocketConfig {

    @Bean
    public LettuceClientConfigurationBuilderCustomizer lettuceCustomizer() {
        return builder -> {
            SocketOptions.KeepAliveOptions keepAlive = SocketOptions.KeepAliveOptions.builder()
                    .enable()
                    .idle(Duration.ofSeconds(3))
                    .interval(Duration.ofSeconds(3))
                    .count(1)
                    .build();

            SocketOptions.TcpUserTimeoutOptions tcpUserTimeout = SocketOptions.TcpUserTimeoutOptions.builder()
                    .enable()
                    .tcpUserTimeout(Duration.ofSeconds(10))
                    .build();

            SocketOptions socketOptions = SocketOptions.builder()
                    .keepAlive(keepAlive)
                    .tcpUserTimeout(tcpUserTimeout)
                    .build();

            ClientOptions clientOptions = ClientOptions.builder()
                    .socketOptions(socketOptions)
                    .build();

            builder.clientOptions(clientOptions);
        };
    }
}
