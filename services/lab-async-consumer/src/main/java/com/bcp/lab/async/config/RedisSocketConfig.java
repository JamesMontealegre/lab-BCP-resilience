package com.bcp.lab.async.config;

import io.lettuce.core.ClientOptions;
import io.lettuce.core.SocketOptions;
import org.springframework.boot.autoconfigure.data.redis.LettuceClientConfigurationBuilderCustomizer;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

import java.time.Duration;

/**
 * Configures TCP socket keep-alive on the Lettuce Redis client.
 * <p>
 * This replicates the same keep-alive parameters used in the BCP production
 * microservices to detect broken TCP connections caused by Azure Redis
 * Live Migration events within an acceptable time window (idle + interval * count <= 6s).
 * <p>
 * Additionally, tcpUserTimeout is configured so that the OS will abort a
 * connection if transmitted data remains unacknowledged for the specified duration.
 */
@Configuration
public class RedisSocketConfig {

    @Bean
    public LettuceClientConfigurationBuilderCustomizer lettuceCustomizer() {
        return builder -> builder.clientOptions(
                ClientOptions.builder()
                        .socketOptions(
                                SocketOptions.builder()
                                        .keepAlive(SocketOptions.KeepAliveOptions.builder()
                                                .enable()
                                                .idle(Duration.ofSeconds(3))
                                                .interval(Duration.ofSeconds(3))
                                                .count(1)
                                                .build())
                                        .tcpUserTimeout(
                                                SocketOptions.TcpUserTimeoutOptions.builder()
                                                        .enable()
                                                        .tcpUserTimeout(Duration.ofSeconds(10))
                                                        .build())
                                        .build())
                        .build());
    }
}
